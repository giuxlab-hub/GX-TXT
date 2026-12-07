# SPDX-License-Identifier: GPL-3.0-or-later
# Fixed GUI read-intent owner. Its private locators describe original managed
# admission, not scientific Workspaces, Documents, actors or reusable grants.
namespace eval ::GX::FunctionGUIRead {
    variable intents {};variable serial 0
    variable selectionGeneration 0;variable sessionGeneration 0
    variable lastSelection {};variable lastSession {};variable installed 0
    variable closePending 0;variable closeStarted 0
}
proc ::GX::FunctionGUIRead::beginApplicationClose {} {
    variable intents;variable closePending;variable closeStarted
    if {$closePending} {return 1}
    if {$intents eq {}} {return 0}
    set closePending 1;set closeStarted [clock milliseconds]
    foreach token [dict keys $intents] {retire $token {GX-TXT is closing}}
    after 0 ::GX::FunctionGUIRead::_closePoll
    return 1
}
proc ::GX::FunctionGUIRead::_closePoll {} {
    variable intents;variable closePending;variable closeStarted
    if {!$closePending || ![winfo exists .]} return
    if {$intents eq {}} {
        set closePending 0
        ::GX::sessionWorkspaceApplicationClose
        return
    }
    set unknown 0
    dict for {token entry} $intents {if {[dict get $entry phase] eq {unknown}} {set unknown 1}}
    if {$unknown || [clock milliseconds]-$closeStarted>300000} {
        set closePending 0
        ::GX::_workspaceApplicationCloseRefused
        ::GX::setStatus {Function read cleanup is unresolved. GX-TXT remains open with its original Job and Resource custody retained.} 100
        return
    }
    ::GX::setStatus {Closing Function reads and waiting for their original Job and Resource owners…} 100
    after 100 ::GX::FunctionGUIRead::_closePoll
}
proc ::GX::FunctionGUIRead::install {} {
    variable installed;variable lastSelection;variable lastSession
    if {$installed} return
    set lastSelection $::GX::variableDatasetChoice;set lastSession $::GX::currentSession
    trace add variable ::GX::variableDatasetChoice write [list ::GX::FunctionGUIRead::changed selection]
    trace add variable ::GX::currentSession write [list ::GX::FunctionGUIRead::changed session]
    set installed 1
}
proc ::GX::FunctionGUIRead::changed {kind args} {
    variable intents;variable selectionGeneration;variable sessionGeneration
    variable lastSelection;variable lastSession
    if {$kind eq {selection}} {
        if {$lastSelection eq $::GX::variableDatasetChoice} return
        set lastSelection $::GX::variableDatasetChoice;incr selectionGeneration
    } else {
        set lastSession $::GX::currentSession;incr sessionGeneration
    }
    foreach token [dict keys $intents] {
        if {$kind eq {selection} && [dict exists $intents $token algebra_request]} continue
        retire $token {The original Dataset selection or Session changed}
    }
    if {[llength [info commands ::GX::FunctionBrowser::changed]]} {::GX::FunctionBrowser::changed}
}
proc ::GX::FunctionGUIRead::fail {kind message} {
    return -code error -errorcode [list GXTXT FunctionGUIRead $kind] $message
}
proc ::GX::FunctionGUIRead::canonicalOwner {scope} {
    set fields {owner_kind session session_dev session_ino uid gui_pid gui_startticks root_token window_token intent_id dataset_id revision_sha256 unit_context_sha256 source_context_sha256 provider_id}
    if {![dict exists $scope owner_kind]} {fail Owner {Missing fixed GUI read owner}}
    set services {mathematical_function_gui_read_v1 mathematical-function-read mathematical_function_browser_inspect_v1 mathematical-function-inspect mathematics_algebra_gui_v1 mathematical-algebra}
    set kind [dict get $scope owner_kind]
    if {![dict exists $services $kind]} {fail Owner {Invalid fixed GUI read owner}}
    set service [dict get $services $kind]
    if {$kind eq {mathematics_algebra_gui_v1}} {
        set fields {owner_kind session session_dev session_ino uid gui_pid gui_startticks root_token window_token intent_id request_sha256 unit_context_sha256 provider_id}
    }
    if {[lsort [dict keys $scope]] ne [lsort $fields] ||
        [dict get $scope provider_id] ne $service} {fail Owner {Invalid fixed GUI read owner}}
    set result {}
    foreach key $fields {
        set value [dict get $scope $key]
        if {$key in {session_dev session_ino uid gui_pid gui_startticks}} {
            if {![regexp {^(0|[1-9][0-9]*)$} $value] || $value>9223372036854775807 ||
                ($key in {session_ino gui_pid gui_startticks} && $value<1)} {fail Owner {Read owner requires exact signed64 identities}}
        } elseif {$key in {revision_sha256 unit_context_sha256 source_context_sha256 request_sha256}} {
            if {![regexp {^[a-f0-9]{64}$} $value]} {fail Owner {Invalid original read expectation identity}}
        } elseif {$key in {root_token window_token intent_id dataset_id}} {
            if {![regexp {^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$} $value]} {fail Owner {Invalid original read intent token}}
        } elseif {$key eq {session}} {
            if {[file pathtype $value] ne {absolute} || [string bytelength $value]>4096 || [regexp {[\x00-\x1f\x7f]} $value]} {fail Owner {Invalid original read Session}}
        }
        dict set result $key $value
    }
    return $result
}
proc ::GX::FunctionGUIRead::_entry {token} {
    variable intents
    if {![dict exists $intents $token]} {fail Lifetime {Unknown or retired GUI read intent}}
    return [dict get $intents $token]
}
proc ::GX::FunctionGUIRead::ownerRetained {scope} {
    set scope [canonicalOwner $scope]
    set entry [_entry [dict get $scope intent_id]]
    if {![dict exists $entry owner] || [dict get $entry owner] ne $scope} {fail Owner {Read owner differs from its actual issued GUI intent}}
    return $scope
}
proc ::GX::FunctionGUIRead::_startticks {} {
    set channel [open /proc/self/stat rb]
    try {set data [read $channel 8192]} finally {close $channel}
    set fields [regexp -all -inline {\S+} [string range $data [expr {[string last ) $data]+1}] end]]
    set ticks [lindex $fields 19]
    if {![string is entier -strict $ticks] || $ticks<1} {fail Owner {Actual GUI process incarnation is unavailable}}
    return $ticks
}
proc ::GX::FunctionGUIRead::_json {path {expected {}}} {
    set captured [::GX::MathematicalWorker::_providerCapture $path 2097152]
    if {$expected ne {} && [dict get $captured sha256] ne $expected} {fail Source {Installed Function metadata differs from its current catalog pin}}
    return [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 [dict get $captured bytes]]]]
}
proc ::GX::FunctionGUIRead::_profileRecords {} {
    set root $::GX::scriptDir
    set catalog [_json [file join $root core mathematics runtime catalog.json]]
    set records {}
    foreach collection {retained_profiles function_profiles physical_surface_profiles koren_static_profiles fourier_profiles laplace_pulse_profiles} {
        if {![dict exists $catalog $collection]} continue
        foreach row [dict get $catalog $collection] {
            if {[dict size $records]>=256} {fail Source {Installed Function profiles exceed their bounded read scope}}
            set provider [dict get $row provider_id]
            if {![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,127}$} $provider] || [dict exists $records $provider]} {fail Source {Installed Function provider must be unique}}
            set relative [dict get $row path]
            if {[file pathtype $relative] ne {relative} || {..} in [file split $relative]} {fail Source {Invalid installed Function profile path}}
            set path [file join $root $relative]
            set profile [_json $path [dict get $row sha256]]
            if {[dict get $profile provider_id] ne $provider} {fail Source {Installed Function profile identity differs from its catalog}}
            set observation [::GX::MathematicalWorker::_providerObservation $provider]
            dict set records $provider [dict create path $path profile $profile declaration [dict get $observation declaration]]
        }
    }
    if {$records eq {}} {fail Source {No original installed Function profile is available}}
    return $records
}
proc ::GX::FunctionGUIRead::profilePath {provider} {
    set records [_profileRecords]
    if {![dict exists $records $provider]} {fail Source {The admitted Function provider has no installed profile}}
    return [dict get $records $provider path]
}
proc ::GX::FunctionGUIRead::_sourcePaths {{purpose viewer}} {
    set root $::GX::scriptDir
    set paths {}
    # Open has not read the canonical Function body yet. Retain all installed
    # fixed Function profiles, rather than trusting a provider hint from a row.
    dict for {provider record} [_profileRecords] {
        set profile [dict get $record profile]
        set relative [dict get $profile backend_manifest path]
        if {[file pathtype $relative] ne {relative} || {..} in [file split $relative]} {fail Source {Invalid installed backend path}}
        set backendPath [file join $root $relative]
        set backend [_json $backendPath [dict get $profile backend_manifest sha256]]
        lappend paths [dict get $record path] [dict get $record declaration descriptor] [dict get $record declaration manifest] $backendPath
        foreach row [dict get $backend framework_files] {
            set relative [dict get $row path]
            if {[file pathtype $relative] ne {relative} || {..} in [file split $relative]} {fail Source {Invalid installed framework source path}}
            lappend paths [file join $root $relative]
        }
        foreach row [dict get $backend runtime_files] {
            set path [dict get $row path]
            if {[file pathtype $path] ne {absolute}} {fail Source {Invalid installed runtime source path}}
            lappend paths $path
        }
    }
    foreach relative {core/tcl/mathematical_function_gui_v1.tcl core/tcl/mathematical_function_viewer_v1.tcl core/python/gxtxt_function_layout_worker_v1.py core/mathematics/function_inspection_v2.py plugins/modules/viewer.mathematics_explorer/module.ini core/tcl/viewer_provider_api_v1.tcl core/tcl/contract_visualizer_api_v1.tcl core/tcl/dataset_viewer_api_v1.tcl core/mathematics/runtime/catalog.json core/mathematics/runtime/implementation.json} {
        lappend paths [file join $root $relative]
    }
    if {$purpose eq {browser}} {
        foreach relative {core/tcl/mathematical_function_browser_v1.tcl core/tcl/dataset_inspection_api_v1.tcl core/python/gxtxt_function_inspection_page_v1.py core/python/gxtxt_core_mathematical_function_inspect_service.py app/dataset_page_actions.tcl app/gui/dataset_preview_sync.tcl} {
            lappend paths [file join $root $relative]
        }
    } elseif {$purpose ne {viewer}} {fail Owner {Unknown fixed Function presentation owner}}
    return [lsort -unique $paths]
}
proc ::GX::FunctionGUIRead::_browserDefinition {symbol} {
    if {[info commands $symbol] eq {}} {return absent}
    if {[interp alias {} $symbol] ne {} || [info procs $symbol] eq {} ||
        [::trace info command $symbol] ne {} || [::trace info execution $symbol] ne {}} {fail Source {The original Browser owner was replaced or traced}}
    set formals {}
    foreach argument [info args $symbol] {
        set hasDefault [info default $symbol $argument default]
        lappend formals [list $argument $hasDefault [expr {$hasDefault?$default:{}}]]
    }
    return [list $formals [info body $symbol]]
}
proc ::GX::FunctionGUIRead::_browserDiscovered {} {
    set names {}
    foreach pattern {::GX::unit* ::GX::_unit* ::GX::loadDatasetRegistry*_before* ::GX::saveDatasetRegistry*_before* ::GX::datasetPublicationV2Finalize*_before* ::GX::_datasetMetadataWriteAll*_before_catalog} {
        lappend names {*}[info commands $pattern]
    }
    return [lsort -unique $names]
}
proc ::GX::FunctionGUIRead::_browserOwnersCapture {} {
    # Capture original source bytes and loaded definitions once per intent.
    # Later pages retain the same immutable snapshot, check physical versions
    # and compare actual loaded definitions without rereading/reparsing files.
    set owners [::GX::FunctionObject::_owners]
    foreach relative {core/tcl/mathematical_function_browser_v1.tcl core/tcl/dataset_inspection_api_v1.tcl app/dataset_page_actions.tcl app/gui/dataset_preview_sync.tcl} {
        set captured [::GX::MathematicalWorker::_providerCapture [file join $::GX::scriptDir $relative] 4194304]
        dict set owners files $relative [dict remove $captured bytes]
        foreach {declaration symbol} [regexp -all -inline -line {^proc[ \t]+(::GX::[^ \t\r\n]+)} [encoding convertfrom utf-8 [dict get $captured bytes]]] {
            dict set owners definitions $symbol [_browserDefinition $symbol]
        }
    }
    dict set owners discovery_names [_browserDiscovered]
    return $owners
}
proc ::GX::FunctionGUIRead::_browserIdentityCurrent {path expected observedFiles} {
    if {[dict exists $observedFiles $path]} {set actual [dict get $observedFiles $path]} else {set actual [::GX::NativeDocument::snapshotCache identity $path]}
    if {[lsort [dict keys $actual]] ne [lsort [dict keys $expected]]} {fail Source {The Browser source identity shape changed}}
    dict for {key value} $expected {if {[dict get $actual $key] ne $value} {fail Source {The original Browser source physical version changed}}}
}
proc ::GX::FunctionGUIRead::_browserOwnersCurrent {expected observedFiles} {
    if {[_browserDiscovered] ne [dict get $expected discovery_names]} {fail Source {The original Unit or Dataset owner set changed}}
    dict for {relative captured} [dict get $expected files] {
        _browserIdentityCurrent [file join $::GX::scriptDir $relative] [dict get $captured physical] $observedFiles
    }
    dict for {symbol definition} [dict get $expected definitions] {
        if {[_browserDefinition $symbol] ne $definition} {fail Source {The original loaded Browser or scientific owner changed}}
    }
    dict for {relative record} [dict get $expected native] {
        lassign $record package identity
        set path [file join $::GX::scriptDir $relative]
        if {[list $path $package] ni [info loaded]} {fail Source {The original Browser native owner is no longer loaded}}
        _browserIdentityCurrent $path $identity $observedFiles
    }
    foreach command {::GX::workspaceNative ::GX::NativeDocument::sourceCapture ::GX::NativeDocument::snapshotCache ::GX::NativeDocument::boundedSourceCapture ::GX::NativeDocument::writeReservedSource} {
        if {[info commands $command] eq {} || [info procs $command] ne {} || [interp alias {} $command] ne {} ||
            [::trace info command $command] ne {} || [::trace info execution $command] ne {}} {fail Source {The original Browser native command changed}}
    }
    return $expected
}
proc ::GX::FunctionGUIRead::_context {paths {purpose viewer} {expectedOwners {}}} {
    variable selectionGeneration;variable sessionGeneration
    set session [::GX::sessionInspectionCurrentSession]
    file lstat $session stat
    if {$stat(type) ne {directory}} {fail Session {The original Session is unavailable}}
    set files [::GX::FunctionObject::_files $paths]
    if {$purpose eq {browser}} {
        set owners [expr {$expectedOwners eq {}?[_browserOwnersCapture]:[_browserOwnersCurrent $expectedOwners $files]}]
    } else {set owners [::GX::FunctionObject::_owners]}
    set context [dict create session $session session_identity [list $stat(dev) $stat(ino) $stat(uid)] \
        document [::GX::interactiveDocumentSessionToken] root [winfo id .] \
        selection_generation $selectionGeneration session_generation $sessionGeneration \
        choice $::GX::variableDatasetChoice unit [::GX::unitRegistryContextCapture] \
        modules [::GX::selectedModuleIds] files $files \
        configuration [_configuration] \
        runtime_python [::GX::runtimeToolRequired python] environment [_environment] \
        owners $owners binding [::GX::FunctionObject::_binding]]
    if {$purpose eq {viewer}} {
        dict set context visualizer [::GX::moduleField viewer.mathematics_explorer dict {}]
        dict set context backend $::GX::viewerBackend(mathematical_function_tk)
        dict set context preference [::GX::contractVisualizerPreferenceGet mathematical.function open]
    } elseif {$purpose eq {browser}} {
        dict set context browser [::GX::FunctionBrowser::captureIdentity]
    } else {fail Owner {Unknown fixed Function presentation owner}}
    return $context
}
proc ::GX::FunctionGUIRead::_configuration {} {
    set values [::GX::ScientificRead::values {cfg configurationValues moduleCfg moduleBinding moduleBindingIdentity repeatableValue}]
    dict for {name pair} $values {
        lassign $pair kind data
        if {$kind eq {array}} {
            set ordered {}
            foreach key [lsort [dict keys $data]] {dict set ordered $key [dict get $data $key]}
            dict set values $name [list array $ordered]
        }
    }
    return $values
}
proc ::GX::FunctionGUIRead::_environment {} {
    set values {}
    foreach name {PATH PYTHONPATH PYTHONHOME PYTHONUSERBASE PYTHONNOUSERSITE LD_LIBRARY_PATH LD_PRELOAD GX2D_TCL_LIBRARY GXTXT_NATIVE_WORKSPACE_ACCESS GXTXT_JOB_ROOT GXTXT_RESOURCE_ROOT GXTXT_RESOURCE_STORAGE HOME XDG_CONFIG_HOME XDG_CACHE_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_RUNTIME_DIR} {
        if {[info exists ::env($name)]} {dict set values $name [list present $::env($name)]} else {dict set values $name absent}
    }
    return $values
}
proc ::GX::FunctionGUIRead::_canonicalCapture {path} {
    set identity [::GX::NativeDocument::snapshotCache identity $path]
    if {[dict get $identity size]<1 || [dict get $identity size]>16777280} {fail Limit {Function inspection canonical metadata exceeds its bounded read profile}}
    return [::GX::NativeDocument::snapshotCache read $path {} 0]
}
proc ::GX::FunctionGUIRead::_canonicalCurrent {token field} {
    variable intents
    set entry [_entry $token];set path [dict get $entry ${field}_path]
    set identity [::GX::NativeDocument::snapshotCache identity $path]
    set verified [::GX::datasetPublicationV2DictDefault $entry ${field}_observed_identity [dict get $entry ${field}_identity]]
    if {$identity eq $verified} return
    if {[dict get $identity size]!=[dict get $entry ${field}_identity size]} {fail Stale {Canonical Function metadata changed after Open began}}
    # Original authorities may rewrite an unchanged Registry while completing
    # a read. Qualify changed physical stamps against the IMMUTABLE entry hash;
    # this is neither a new scientific revision nor repeated Registry parsing.
    try {
        set checked [::GX::NativeDocument::snapshotCache read $path [dict get $entry ${field}_sha256] 0]
    } trap {GXTXT DOCUMENT CACHE SHA_MISMATCH} {} {
        fail Stale {The published Function metadata changed. Reopen the Dataset to use its current revision.}
    }
    if {[dict get $checked identity] ne $identity} {fail Stale {Canonical Function metadata changed during byte qualification}}
    dict set intents $token ${field}_observed_identity $identity
}
proc ::GX::FunctionGUIRead::capture {id task} {
    variable intents;variable serial
    if {[dict size $intents]>=8 || ![winfo exists .]} {fail Busy {Close a pending function read before starting another}}
    set id [::GX::datasetPublicationV2ValidateId dataset $id]
    if {![dict exists $::GX::ScientificRead::openTasks $task] ||
        [dict get $::GX::ScientificRead::openTasks $task id] ne $id ||
        [dict get $::GX::ScientificRead::openTasks $task choice] ne $::GX::variableDatasetChoice ||
        [dict get $::GX::ScientificRead::openTasks $task session] ne $::GX::currentSession} {fail Owner {Function inspection requires its actual original Dataset Open intent}}
    install
    # Original discovery lazily registers Viewer presentation preferences.
    # Complete that ordinary getter before the immutable configuration fence;
    # it neither enables a Module nor opens/evaluates/publishes a Dataset.
    ::GX::contractVisualizerCandidates mathematical.function open
    ::GX::native2DEnsure
    set paths [_sourcePaths]
    set context [_context $paths]
    set token function-intent-[incr serial]-[::GX::parallelOctaveRandomToken]
    set driver [::GX::_scriptCoreServiceMetadata mathematical-function-read]
    set registryPath [::GX::datasetRegistryPath [dict get $context session]]
    set registry [_canonicalCapture $registryPath]
    dict set intents $token [dict create id $id task $task purpose viewer service mathematical-function-read paths $paths context $context eligible 1 phase captured \
        registry_path $registryPath registry_identity [dict get $registry identity] registry_sha256 [dict get $registry sha256] \
        driver [dict create sha256 [dict get $driver sha256] revision [dict get $driver revision] version [dict get $driver version]] \
        locator [dict create revision 0 value [list null {}]]]
    return $token
}
proc ::GX::FunctionGUIRead::captureBrowser {id panel} {
    variable intents;variable serial;variable closePending
    if {$closePending} {fail Lifetime {GX-TXT is closing; no new Function Browser read can start}}
    if {[dict size $intents]>=8 || ![winfo exists .]} {fail Busy {Close a pending Function read before starting another}}
    set id [::GX::datasetPublicationV2ValidateId dataset $id]
    set identity [::GX::FunctionBrowser::captureIdentity]
    if {[dict get $identity id] ne $id || [dict get $identity panel] ne $panel} {fail Owner {Function inspection requires the actual active Browser page}}
    install
    set paths [_sourcePaths browser];set context [_context $paths browser]
    set token function-intent-[incr serial]-[::GX::parallelOctaveRandomToken]
    set driver [::GX::_scriptCoreServiceMetadata mathematical-function-inspect]
    set registryPath [::GX::datasetRegistryPath [dict get $context session]]
    set registry [_canonicalCapture $registryPath]
    dict set intents $token [dict create id $id purpose browser service mathematical-function-inspect paths $paths context $context eligible 1 phase captured \
        registry_path $registryPath registry_identity [dict get $registry identity] registry_sha256 [dict get $registry sha256] \
        driver [dict create sha256 [dict get $driver sha256] revision [dict get $driver revision] version [dict get $driver version]] \
        locator [dict create revision 0 value [list null {}]]]
    return $token
}
proc ::GX::FunctionGUIRead::booleanCurrent {token} {expr {![catch {current $token}]}}
proc ::GX::FunctionGUIRead::readBrowserRevision {token callback} {
    variable intents
    set entry [current $token]
    if {[dict get $entry purpose] ne {browser} || [dict get $entry phase] ne {captured} ||
        [dict exists $entry browser_revision_request]} {fail Owner {The Browser requires its first original revision request}}
    set request [::GX::ScientificRead::request revision [dict get $entry context session] [list [dict get $entry id]] \
        [list ::GX::FunctionGUIRead::booleanCurrent $token] [list ::GX::FunctionGUIRead::_browserRevision $token $callback]]
    dict set intents $token browser_revision_request $request
    dict set intents $token presentation_reads [list $request]
    return $request
}
proc ::GX::FunctionGUIRead::_browserRevision {token callback request response} {
    variable intents
    if {![dict exists $intents $token]} return
    if {[catch {
        set entry [current $token]
        if {[dict get $entry purpose] ne {browser} || [dict get $entry phase] ne {captured} ||
            [dict get $entry browser_revision_request] ne $request || ![dict get $response ok]} {fail Owner {The original Browser revision request did not complete}}
        set revision [dict get $response result]
        _pinCanonicalRevision $token $revision
    } reason]} {
        retire $token $reason
        uplevel #0 [list {*}$callback $token [dict create ok 0 error $reason]]
        return
    }
    uplevel #0 [list {*}$callback $token [dict create ok 1 revision $revision]]
}
proc ::GX::FunctionGUIRead::pinRevision {token revision} {
    variable intents
    set entry [current $token];set task [dict get $entry task]
    if {![dict exists $::GX::ScientificRead::openTasks $task revision] ||
        [dict get $::GX::ScientificRead::openTasks $task revision] ne $revision ||
        [dict get $entry phase] ne {captured}} {fail Owner {Function read requires the first original Open revision}}
    return [_pinCanonicalRevision $token $revision]
}
proc ::GX::FunctionGUIRead::_pinCanonicalRevision {token revision} {
    variable intents
    set entry [current $token]
    if {$revision eq {} || [string bytelength $revision]>65536 || [dict exists $entry revision]} {fail Owner {Invalid or replaced first canonical Function revision}}
    lassign [::GX::_datasetMetadataPath [dict get $entry context session] [dict get $entry id]] relative metadata
    dict set entry metadata_path $metadata
    set metadataCapture [_canonicalCapture $metadata]
    dict set entry metadata_identity [dict get $metadataCapture identity]
    dict set entry metadata_sha256 [dict get $metadataCapture sha256]
    set payload [::GX::datasetResolvePath [dict get $entry context session] [dict get $entry id]]
    dict set entry payload_path $payload
    dict set entry payload_identity [::GX::NativeDocument::snapshotCache identity $payload]
    dict set entry revision $revision
    dict set intents $token $entry
    return $revision
}
proc ::GX::FunctionGUIRead::current {token} {
    variable intents
    set entry [_entry $token]
    if {![dict get $entry eligible] || ![winfo exists .]} {fail Stale {The original Function read intent retired}}
    if {[dict exists $entry algebra_request]} {
        if {![::GX::MathematicsAlgebra::current $token] ||
            [dict get [::GX::unitRegistryContextCapture] fingerprint_sha256] ne [dict get $entry owner unit_context_sha256]} {
            fail Stale {The original Algebra selection, Session or Units changed}
        }
        return $entry
    }
    set purpose [dict get $entry purpose]
    set expectedOwners [expr {$purpose eq {browser} ? [dict get $entry context owners] : {}}]
    set observed [_context [dict get $entry paths] $purpose $expectedOwners]
    if {$observed ne [dict get $entry context]} {
        set changed {}
        dict for {key value} $observed {if {![dict exists $entry context $key] || $value ne [dict get $entry context $key]} {lappend changed $key}}
        dict set intents $token last_context_changes $changed
        if {{owners} in $changed} {
            set definitions {}
            dict for {name value} [dict get $observed owners definitions] {
                if {![dict exists $entry context owners definitions $name] || $value ne [dict get $entry context owners definitions $name]} {lappend definitions $name}
            }
            dict set intents $token last_owner_changes $definitions
        }
        fail Stale {The function read's original GUI, Session, selection, Unit or source changed}
    }
    _canonicalCurrent $token registry
    if {[dict exists $entry metadata_path]} {_canonicalCurrent $token metadata}
    if {[dict exists $entry payload_path] &&
        [::GX::NativeDocument::snapshotCache identity [dict get $entry payload_path]] ne [dict get $entry payload_identity]} {fail Stale {The original function payload changed}}
    if {[dict exists $entry window] && (![winfo exists [dict get $entry window]] ||
        [winfo id [dict get $entry window]] ne [dict get $entry window_id])} {fail Stale {The original function window was replaced}}
    return $entry
}
proc ::GX::FunctionGUIRead::bind {token window revision} {
    variable intents
    set entry [current $token]
    if {[dict get $entry phase] ne {captured} || ![winfo exists $window] || $revision eq {} || [string bytelength $revision]>65536 ||
        ![dict exists $entry revision] || [dict get $entry revision] ne $revision} {fail Owner {Invalid actual GUI read binding}}
    set context [dict get $entry context]
    lassign [dict get $context session_identity] dev ino uid
    set hash [::GX::NativeDocument::snapshotCache digest [encoding convertto utf-8 $context]]
    set kind [expr {[dict get $entry purpose] eq {browser}?{mathematical_function_browser_inspect_v1}:{mathematical_function_gui_read_v1}}]
    if {[dict get $entry purpose] eq {browser} && $window ne [dict get $context browser panel]} {fail Owner {Browser binding requires its original page}}
    set scope [canonicalOwner [dict create owner_kind $kind session [dict get $context session] \
        session_dev $dev session_ino $ino uid $uid gui_pid [pid] gui_startticks [_startticks] \
        root_token root-[dict get $context root] window_token window-[winfo id $window]-[::GX::parallelOctaveRandomToken] \
        intent_id $token dataset_id [dict get $entry id] revision_sha256 [::GX::NativeDocument::snapshotCache digest [encoding convertto utf-8 $revision]] \
        unit_context_sha256 [dict get $context unit fingerprint_sha256] source_context_sha256 $hash provider_id [dict get $entry service]]]
    dict set entry owner $scope;dict set entry window $window;dict set entry window_id [winfo id $window]
    dict set entry revision $revision;dict set entry phase bound;dict set intents $token $entry
    ::bind $window <Destroy> +[list ::GX::FunctionGUIRead::windowDestroyed $token $window %W]
    return $scope
}
proc ::GX::FunctionGUIRead::ownerCurrent {scope} {
    set scope [ownerRetained $scope]
    set entry [current [dict get $scope intent_id]]
    # Conservative native physical guards reject Registry/metadata changes
    # without reloading the whole Registry at every readiness/prepare phase.
    # They grant no science: the fixed managed service validates the saved full
    # revision, and final adoption must requalify that same original revision.
    return $scope
}
proc ::GX::FunctionGUIRead::checkDriver {scope metadata} {
    set scope [ownerCurrent $scope];set entry [_entry [dict get $scope intent_id]]
    set current [dict create sha256 [dict get $metadata sha256] revision [dict get $metadata revision] version [dict get $metadata version]]
    if {$current ne [dict get $entry driver]} {fail Source {The fixed function-read driver changed after original intent capture}}
}
proc ::GX::FunctionGUIRead::locatorGet {scope} {
    set scope [ownerRetained $scope]
    return [dict get [_entry [dict get $scope intent_id]] locator]
}
proc ::GX::FunctionGUIRead::locatorCAS {scope revision value} {
    variable intents
    set scope [ownerCurrent $scope];set token [dict get $scope intent_id]
    set receipt [locatorGet $scope]
    if {[dict get $receipt revision] ne $revision} {fail Owner {Original read locator was superseded}}
    set receipt [dict create revision [expr {$revision+1}] value $value]
    dict set intents $token locator $receipt
    return $receipt
}
proc ::GX::FunctionGUIRead::abandonUnbound {token} {
    variable intents
    if {[dict exists $intents $token] && [dict get $intents $token phase] eq {captured}} {
        # No ready owner or submission can exist before the window binding.
        if {[dict exists $intents $token presentation_reads]} {
            retire $token {The original Function page closed before binding}
            return
        }
        dict unset intents $token
    }
}
proc ::GX::FunctionGUIRead::_emit {token response} {
    variable intents
    if {![dict exists $intents $token] || [dict exists $intents $token notified]} return
    dict set intents $token notified 1
    if {[dict exists $intents $token callback] && [dict get $intents $token callback] ne {}} {
        if {[catch {uplevel #0 [list {*}[dict get $intents $token callback] $token $response]} reason]} {
            dict set intents $token presentation_error [string range $reason 0 2047]
        }
    }
}
proc ::GX::FunctionGUIRead::deferBrowserStart {token revision} {
    variable intents
    set entry [_entry $token]
    if {![dict get $entry eligible] || [dict get $entry purpose] ne {browser} ||
        [dict get $entry phase] ne {bound} || [dict get $entry revision] ne $revision ||
        [dict exists $entry bound_start_dispatch]} {fail Owner {Deferred start requires the same original bound Browser intent}}
    dict set intents $token bound_start_dispatch [after 0 [list ::GX::FunctionGUIRead::_browserStart $token $revision]]
}
proc ::GX::FunctionGUIRead::_browserStart {token revision} {
    variable intents
    if {![dict exists $intents $token bound_start_dispatch]} return
    dict unset intents $token bound_start_dispatch
    ::GX::FunctionBrowser::start $token $revision
}
proc ::GX::FunctionGUIRead::start {token window revision callback} {
    variable intents
    ::GX::ScientificRead::actorEligible
    if {$callback eq {}} {fail Owner {Function inspection requires its original completion owner}}
    # The registered backend binds its real window before the original Open
    # coroutine returns. Managed readiness starts only after its Module wrapper
    # has unwound; a deferred start must not recapture a later GUI context.
    set entry [current $token]
    if {[dict get $entry phase] ne {bound} || [dict get $entry window] ne $window ||
        [dict get $entry revision] ne $revision} {fail Owner {Start requires the previously bound original Function window}}
    return [_startManagedRead $token $entry $callback]
}
proc ::GX::FunctionGUIRead::startAlgebra {token w request callback} {
    variable intents;variable closePending
    ::GX::ScientificRead::actorEligible
    if {$closePending || [dict exists $intents $token] || ![::GX::MathematicsAlgebra::current $token]} {
        fail Stale {The Algebra selection is unavailable or closing}
    }
    set python [::GX::runtimeToolRequired python]
    if {[catch {exec $python -B -c {import jsonschema} 2>@1} detail]} {
        if {![regexp -line {^(?:ModuleNotFoundError|ImportError): .+$} $detail reason]} {
            set reason [lindex [split [string trim $detail] \n] 0]
        }
        fail Dependency "Algebra needs the jsonschema package in the configured Python runtime ($python). $reason"
    }
    set window $w.pages.algebra
    lassign [::GX::MathematicsAlgebra::context $w] session dev ino uid
    set meta [::GX::_scriptCoreServiceMetadata mathematical-algebra]
    set owner [canonicalOwner [dict create owner_kind mathematics_algebra_gui_v1 session $session \
        session_dev $dev session_ino $ino uid $uid gui_pid [pid] gui_startticks [_startticks] \
        root_token root-[winfo id .] window_token window-[winfo id $window]-[::GX::parallelOctaveRandomToken] \
        intent_id $token request_sha256 [::GX::NativeDocument::snapshotCache digest [encoding convertto utf-8 $request]] \
        unit_context_sha256 [dict get [::GX::unitRegistryContextCapture] fingerprint_sha256] provider_id mathematical-algebra]]
    set entry [dict create purpose algebra owner $owner window $window eligible 1 phase bound algebra_request $request \
        driver [dict create sha256 [dict get $meta sha256] revision [dict get $meta revision] version [dict get $meta version]] \
        locator [dict create revision 0 value [list null {}]]]
    dict set intents $token $entry
    return [_startManagedRead $token $entry $callback]
}
proc ::GX::FunctionGUIRead::_startManagedRead {token entry callback} {
    variable intents
    set scope [dict get $entry owner]
    dict set intents $token callback $callback
    dict set intents $token phase readiness
    set readinessCallback [list ::GX::FunctionGUIRead::_ready $token]
    if {[dict get $entry purpose] eq {browser}} {set readinessCallback [list ::GX::FunctionGUIRead::_readyDeferred $token]}
    if {[catch {::GX::_scriptJobTrackedRecover $scope $readinessCallback} receipt options]} {
        dict for {rid request} $::GX::scriptJobRequests {
            if {[dict exists $request tracked_readiness] && [dict get $request owner_scope] eq $scope} {
                dict set intents $token readiness $rid
            }
        }
        retire $token $receipt
        return -options $options $receipt
    }
    dict set intents $token readiness [dict get $receipt recovery_id]
    return $token
}
proc ::GX::FunctionGUIRead::_readyDeferred {token response} {
    variable intents
    if {![dict exists $intents $token] || ![dict get $intents $token eligible] ||
        [dict exists $intents $token readiness_dispatch]} return
    # Let the original readiness callback unwind before submission. Retain its
    # exact response and every original current check on the next event turn.
    dict set intents $token readiness_dispatch [after 0 [list ::GX::FunctionGUIRead::_ready $token $response]]
}
proc ::GX::FunctionGUIRead::windowDestroyed {token window actual} {
    if {$window eq $actual} {retire $token {The original Function presentation closed}}
}
proc ::GX::FunctionGUIRead::_ready {token response} {
    variable intents
    if {![dict exists $intents $token] || [dict get $intents $token phase] ne {readiness}} return
    if {[dict exists $intents $token readiness_dispatch]} {dict unset intents $token readiness_dispatch}
    set stale [catch {current $token}]
    if {$stale || ![dict get $response ok]} {
        set message {The original Function read readiness ended without a scientific submission}
        if {$stale} {
            set message {The original Function read selection, Session or source changed before scientific submission}
        } elseif {[dict exists $intents $token readiness] &&
                  [dict exists $response recovery_id] && [dict exists $response owner_scope] &&
                  [dict get $response recovery_id] eq [dict get $intents $token readiness] &&
                  [dict get $response owner_scope] eq [dict get $intents $token owner] &&
                  [dict exists $response error]} {
            # Use fixed descriptions only. Raw helper output may include an
            # unrelated owner, an OS path, or arbitrary diagnostic data.
            switch -exact -- [dict get $response error] {
                {disk I/O error} -
                {database or disk is full} -
                {No space left on device} {
                    set message {Job storage is unavailable. Check that the configured storage is writable and has free space before retrying}
                }
                {Original admission authority recovery: timeout} -
                {Original owner recovery exceeded its finite metadata deadline} {
                    set message {The original Job authority did not respond within the readiness deadline}
                }
                {Original owner readiness cancelled: cancelled; no non-admission certificate} {
                    set message {Function read readiness was cancelled}
                }
            }
        }
        dict set intents $token eligible 0;dict set intents $token phase finishing
        _emit $token [dict create ok 0 error $message]
        after 0 [list ::GX::FunctionGUIRead::_drain $token]
        return
    }
    set entry [_entry $token];set scope [dict get $entry owner]
    set service [dict get $scope provider_id]
    if {$service eq {mathematical-algebra}} {
        set request [dict get $entry algebra_request]
    } else {
        set pairs {}
        foreach {key value} [list schema gxtxt.${service}.request.v1 request_id $token \
            dataset_id [dict get $entry id] expected_revision [dict get $entry revision] \
            expected_unit_context_sha256 [dict get $scope unit_context_sha256]] {dict set pairs $key [list text $value]}
        set request [::GX::nativeWorkspaceJsonEncode [list object $pairs]]
    }
    if {[catch {
        set pending [::GX::_scriptJobSubmitCoreTracked $service [dict create request $request] \
            [dict create session [dict get $scope session] _admission_owner_scope $scope] \
            [list ::GX::FunctionGUIRead::_admitted $token]]
    } reason]} {
        # The original engine issues its trusted owner before helper launch.
        # Recover that retained association even if invocation returned an error.
        dict for {sid job} $::GX::scriptJobRequests {
            if {[dict exists $job trusted_owner] && [dict exists $job capsule owner_scope] &&
                [dict get $job capsule owner_scope] eq $scope} {
                dict set intents $token submission $sid;dict set intents $token capsule [dict get $job capsule]
            }
        }
        retire $token $reason
        if {![dict exists $intents $token submission]} {
            dict set intents $token phase finishing;after 0 [list ::GX::FunctionGUIRead::_drain $token]
        }
        return
    }
    dict set intents $token submission [dict get $pending submission_id]
    dict set intents $token capsule [dict get $pending admission_owner]
    dict set intents $token phase admission
}
proc ::GX::FunctionGUIRead::retire {token reason} {
    variable intents
    if {![dict exists $intents $token]} return
    dict set intents $token eligible 0
    if {[dict exists $intents $token algebra_request] && [dict exists $intents $token terminal] &&
        [dict get $intents $token terminal resource_disposition status] eq {resolved} &&
        [dict get $intents $token phase] in {delivering acknowledging finishing}} {
        ::GX::MathematicsAlgebra::retired $token $reason
        finishPresentation $token
        return
    }
    foreach dispatch {bound_start_dispatch readiness_dispatch} {
        if {[dict exists $intents $token $dispatch]} {
            after cancel [dict get $intents $token $dispatch]
            dict unset intents $token $dispatch
        }
    }
    if {[dict exists $intents $token presentation_reads]} {
        foreach request [dict get $intents $token presentation_reads] {::GX::ScientificRead::cancel $request}
    }
    if {[dict get $intents $token purpose] eq {browser}} {
        ::GX::FunctionBrowser::retired $token $reason
    } elseif {![dict exists $intents $token algebra_request] && [llength [info commands ::GX::FunctionViewer::retired]]} {
        ::GX::FunctionViewer::retired $token $reason
    }
    _emit $token [dict create ok 0 error $reason]
    if {[dict exists $intents $token acknowledged]} {
        dict set intents $token phase finishing;after 0 [list ::GX::FunctionGUIRead::_drain $token]
        return
    }
    if {![dict exists $intents $token capsule]} {
        # Readiness cannot launch science; finish/cancel only its actual helper
        # owner, then keep the intent until that channel is reaped. This is not
        # a CLOSED receipt for any scientific submission ID.
        if {[dict exists $intents $token readiness]} {
            set rid [dict get $intents $token readiness]
            if {[dict exists $::GX::scriptJobRequests $rid helper]} {
                ::GX::scriptJobRequestCancel [dict get $::GX::scriptJobRequests $rid helper] cancelled
            }
            ::GX::scriptJobRequestCancel $rid cancelled
        }
        if {[dict get $intents $token purpose] eq {browser} ||
            [dict get $intents $token phase] ne {captured} || [dict exists $intents $token presentation_reads]} {
            dict set intents $token phase finishing;after 0 [list ::GX::FunctionGUIRead::_drain $token]
        }
        return
    }
    if {[dict exists $intents $token capsule] && ![dict exists $intents $token retirement_started]} {
        dict set intents $token retirement_started 1
        if {[catch {::GX::_scriptJobTrackedResolve [dict get $intents $token capsule] \
            [list ::GX::FunctionGUIRead::_admitted $token] 1 1} diagnostic]} {
            dict set intents $token phase unknown;dict set intents $token diagnostic $diagnostic
        }
    }
}
proc ::GX::FunctionGUIRead::_admitted {token response} {
    variable intents
    if {![dict exists $intents $token]} return
    if {[dict get $response ok] && [dict get $response result admission_state] eq {ACCEPTED}} {
        if {[dict exists $intents $token job] && [dict get $intents $token job] ne [dict get $response result job_id]} {
            dict set intents $token phase unknown
            dict set intents $token diagnostic {The original read association returned a different Job}
            return
        }
        dict set intents $token capsule [dict get $response result admission_owner]
        dict set intents $token job [dict get $response result job_id]
        if {[dict get $intents $token phase] in {delivering acknowledging finishing}} return
        dict set intents $token phase observing
        _wait $token
    } elseif {[dict exists $response closed_before_admission] && [dict get $response closed_before_admission]} {
        dict set intents $token phase finishing
        _emit $token [dict create ok 0 error {The original function admission closed before a Job was accepted}]
        after 0 [list ::GX::FunctionGUIRead::_drain $token]
    } else {
        dict set intents $token phase unknown;dict set intents $token diagnostic $response
        _emit $token [dict create ok 0 error {The original function admission remains unresolved; its custody is retained}]
    }
}
proc ::GX::FunctionGUIRead::_wait {token} {
    variable intents
    if {[dict exists $intents $token observer_after]} {dict unset intents $token observer_after}
    if {![dict exists $intents $token] || [dict exists $intents $token observer]} return
    dict set intents $token observer [::GX::_scriptJobTrackedWait [dict get $intents $token capsule] \
        [dict get $intents $token job] [list ::GX::FunctionGUIRead::_terminal $token]]
}
proc ::GX::FunctionGUIRead::_terminal {token response} {
    variable intents
    if {![dict exists $intents $token]} return
    dict unset intents $token observer
    if {![dict get $response ok] || [dict get $response result resource_disposition status] eq {unknown}} {
        dict set intents $token phase unknown;dict set intents $token diagnostic $response
        _emit $token [dict create ok 0 error {The original function Job or Resource disposition is unproven; custody is retained}]
        return
    }
    dict set intents $token terminal [dict get $response result]
    if {[dict get $response result resource_disposition status] eq {pending}} {
        set previousPhase [dict get $intents $token phase]
        dict set intents $token phase resource_pending
        dict set intents $token observer_after [after 2000 [list ::GX::FunctionGUIRead::_wait $token]]
        if {$previousPhase ne {resource_pending} && [dict exists $intents $token algebra_request]} {
            ::GX::MathematicsAlgebra::waitingForResource $token
        }
        return
    }
    set entry [_entry $token]
    set contextCode [catch {current $token} contextReason]
    if {$contextCode} {dict set intents $token diagnostic $contextReason}
    set facet [expr {[dict exists $entry algebra_request] ? {algebra} : {function_read}}]
    if {[dict get $response result state] eq {COMPLETED} && !$contextCode &&
        [dict get $response result ${facet}_validation] eq {verified}} {
        # Completion supplies the actual original Job identity only. The fixed
        # presentation owner must authenticate/consume bytes before displaying.
        dict set intents $token phase delivering
        _emit $token [dict create ok 1 job_id [dict get $entry job] capsule [dict get $entry capsule] \
            ${facet}_result [dict get $response result ${facet}_result]]
        if {![dict exists $intents $token presentation_error]} return
    } elseif {$facet eq {algebra} && !$contextCode} {
        set terminal [dict get $response result]
        switch -- [dict get $terminal state] {
            FAILED {
                set reason {The Algebra Job failed. No new result is available.}
                if {[dict exists $terminal algebra_error]} {set reason [dict get $terminal algebra_error]}
            }
            CANCELLED {set reason {The Algebra Job was cancelled.}}
            INTERRUPTED {set reason {The Algebra Job was interrupted.}}
            default {set reason {The Algebra result could not be verified.}}
        }
        _emit $token [dict create ok 0 error $reason]
    } else {_emit $token [dict create ok 0 error {The function read ended or its original presentation context changed}]}
    finishPresentation $token
}
proc ::GX::FunctionGUIRead::finishPresentation {token} {
    variable intents
    if {![dict exists $intents $token] || ![dict exists $intents $token terminal] ||
        [dict get $intents $token terminal resource_disposition status] ne {resolved} ||
        [dict get $intents $token phase] in {acknowledging finishing presented}} return
    set entry [_entry $token]
    dict set intents $token phase acknowledging
    ::GX::_scriptJobTrackedAcknowledge [dict get $entry owner] [dict get $entry submission] \
        [dict get $entry job] [list ::GX::FunctionGUIRead::_acknowledged $token]
}
proc ::GX::FunctionGUIRead::_acknowledged {token response} {
    variable intents
    if {![dict exists $intents $token]} return
    if {![dict get $response ok] || ![dict exists $response result handled] || ![dict get $response result handled]} {
        dict set intents $token phase unknown;dict set intents $token diagnostic $response
        return
    }
    dict set intents $token acknowledged 1;dict set intents $token phase finishing
    after 0 [list ::GX::FunctionGUIRead::_drain $token]
}
proc ::GX::FunctionGUIRead::_drain {token} {
    variable intents
    if {![dict exists $intents $token] || [dict get $intents $token phase] ne {finishing}} return
    set entry [_entry $token];set helpers {}
    foreach dispatch {bound_start_dispatch readiness_dispatch} {
        if {[dict exists $entry $dispatch]} {
            after cancel [dict get $entry $dispatch]
            dict unset intents $token $dispatch
        }
    }
    if {[dict exists $entry observer_after]} {
        after cancel [dict get $entry observer_after];dict unset intents $token observer_after
    }
    if {[dict exists $entry observer]} {lappend helpers [dict get $entry observer]}
    if {[dict exists $entry presentation_helpers]} {lappend helpers {*}[dict get $entry presentation_helpers]}
    if {[dict exists $entry presentation_reads]} {
        foreach read [dict get $entry presentation_reads] {
            if {[dict exists $::GX::ScientificRead::requests $read]} {after 100 [list ::GX::FunctionGUIRead::_drain $token];return}
        }
    }
    if {[dict exists $entry readiness] && [dict exists $::GX::scriptJobRequests [dict get $entry readiness] helper]} {
        lappend helpers [dict get $::GX::scriptJobRequests [dict get $entry readiness] helper]
    }
    if {[dict exists $entry submission] && [dict exists $::GX::scriptJobRequests [dict get $entry submission] owned_read_helpers]} {
        lappend helpers {*}[dict get $::GX::scriptJobRequests [dict get $entry submission] owned_read_helpers]
    }
    foreach helper $helpers {
        if {[dict exists $::GX::scriptJobRequests $helper]} {after 100 [list ::GX::FunctionGUIRead::_drain $token];return}
    }
    if {![dict exists $entry algebra_request] && [dict get $entry eligible] && [dict exists $entry window] && [winfo exists [dict get $entry window]]} {
        dict set intents $token phase presented
    } else {dict unset intents $token}
}
