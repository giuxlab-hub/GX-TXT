# SPDX-License-Identifier: GPL-3.0-only
# The graphical adapter reuses the headless provider and the original Workspace schema.
source [file join [file dirname [info script]] workspace.tcl]
namespace eval ::ELEC::SurfaceCheck {
    variable root [file dirname [file dirname [info script]]]
    variable window .elecOpenFOAMSurfaceCheck
    variable document {};variable selectedDocument {};variable state {};variable prepared {};variable preparedIdentity {};variable preparedDestination {};variable job {}
    variable dataset {};variable exportSHA {};variable inputUnit {};variable unitDeclaration {};variable status {Select a task or create one to bind an original STL.}
    variable token {};variable documents {}
}
proc ::ELEC::SurfaceCheck::guard {} {
    variable token
    if {$token eq {} || $token ne [::GX::interactiveDocumentSessionToken]} {error {Session lifetime changed; reopen the task Viewer}}
}
proc ::ELEC::SurfaceCheck::safe {command} {
    variable window;variable status
    if {[catch {guard;uplevel #0 $command} value options]} {set status $value;tk_messageBox -parent $window -icon error -title {OpenFOAM SurfaceCheck} -message $value;return}
    return $value
}
proc ::ELEC::SurfaceCheck::discard {} {
    variable prepared;variable preparedIdentity;variable preparedDestination
    if {$prepared ne {}} {::GX::scientificExecutionDiscard $prepared;set prepared {}}
    set preparedIdentity {};set preparedDestination {}
}
proc ::ELEC::SurfaceCheck::new {} {
    variable document;variable selectedDocument;variable state;variable dataset;variable exportSHA;variable inputUnit;variable unitDeclaration;variable status;variable job
    discard
    set state [dict create version 1 record_kind source_task dataset_id {} source_unit mm]
    set rec [::GX::sessionWorkspaceCreate elec_openfoam_surfacecheck [::GX::sessionWorkspaceAvailableName {SurfaceCheck task}] $state]
    set document [dict get $rec workspace_id];set selectedDocument $document
    set dataset {};set exportSHA {};set inputUnit {};set unitDeclaration {};set job {}
    set status "Created task $document. Select an STL Dataset to bind."
    refresh
}
proc ::ELEC::SurfaceCheck::refresh {} {
    variable window;variable documents
    set documents {};foreach r [::GX::sessionWorkspaceList] {if {[dict get $r provider_id] eq {elec_openfoam_surfacecheck}} {lappend documents [dict get $r workspace_id]}}
    $window.doc configure -values $documents
    set ids {};foreach id [::GX::datasetRegistryIds] {if {[::GX::datasetField $id contract] eq {geometry.mesh} && [string tolower [::GX::datasetField $id format]] eq {stl}} {lappend ids $id}}
    $window.dataset configure -values $ids
}
proc ::ELEC::SurfaceCheck::openDocument {id} {
    variable document;variable selectedDocument;variable state;variable dataset;variable exportSHA;variable inputUnit;variable unitDeclaration;variable status;variable job
    discard
    set rec [::GX::sessionWorkspaceGet $id]
    if {[dict get $rec provider_id] ne {elec_openfoam_surfacecheck}} {error {Different Workspace owner}}
    set document $id;set selectedDocument $id;set state [dict get $rec payload];validate $state;set dataset [dict get $state dataset_id]
    set exportSHA [::GX::datasetPublicationV2DictDefault $state expected_export_sha256 {}]
    set unitDeclaration [::GX::datasetPublicationV2DictDefault $state unit_declaration {}]
    set inputUnit [expr {[::GX::datasetPublicationV2DictDefault $state unit_basis metadata] eq {explicit_declaration} ? [dict get $state source_unit] : {}}]
    set job [::GX::datasetPublicationV2DictDefault $state job_id {}]
    set status "Opened actual document $id; kind [dict get $state record_kind]; retained Job $job. Source resources are reverified at Prepare."
}
proc ::ELEC::SurfaceCheck::sourceUnits {dataset selected declaration} {
    set metadata [::GX::datasetMetadataRead $::GX::currentSession $dataset]
    set declared [::GX::datasetPublicationV2DictDefault $metadata geometry.working_unit {}]
    if {$declared ne {}} {
        if {$declared ni {m mm}} {error {Dataset unit is unsupported; publish an explicit native m/mm variant instead}}
        if {$selected ne {} && $selected ne $declared} {error {Explicit selection conflicts with native Dataset coordinate unit}}
        return [dict create source_unit $declared dataset_declared_unit $declared unit_basis metadata unit_declaration {}]
    }
    if {$selected ni {m mm} || [string trim $declaration] eq {} || [string length $declaration]>2048} {error {Unitless STL requires an explicit m/mm declaration and bounded source evidence}}
    return [dict create source_unit $selected dataset_declared_unit {} unit_basis explicit_declaration unit_declaration $declaration]
}
proc ::ELEC::SurfaceCheck::bindSource {} {
    variable document;variable state;variable dataset;variable exportSHA;variable inputUnit;variable unitDeclaration;variable status
    if {$document eq {} || [dict get $state record_kind] ne {source_task}} {error {Create/open a source task, not a Job receipt, first}}
    if {![regexp {^[0-9a-f]{64}$} $exportSHA]} {error {Enter exact independently verified exported STL SHA256}}
    if {[::GX::datasetField $dataset contract] ne {geometry.mesh} || [string tolower [::GX::datasetField $dataset format]] ne {stl}} {error {Only canonical STL geometry.mesh source admitted}}
    discard
    set units [sourceUnits $dataset $inputUnit $unitDeclaration]
    set sourceUnit [dict get $units source_unit]
    set scene [::GX::native3DGeometryOpen $document]
    try {set intake [::GX::native3DGeometryImportDataset $scene $dataset $sourceUnit [expr {[dict get $units unit_basis] eq {explicit_declaration} ? $sourceUnit : {}}]];set b [dict get $intake dataset_binding]} finally {::GX::native3DGeometryClose $scene}
    foreach {key value} [list source_format stl input_unit $sourceUnit working_unit $sourceUnit] {if {[dict get $b $key] ne $value} {error "Source unit/intake binding rejected: $key = [dict get $b $key]"}}
    if {[dict get $b assumed_input_unit] != [expr {[dict get $units unit_basis] eq {explicit_declaration}}] || [dict get $b dataset_declared_unit] ne [dict get $units dataset_declared_unit] || ![string is double -strict [dict get $b coordinate_factor]] || [dict get $b coordinate_factor] != 1} {error {Unit evidence changed or coordinate conversion attempted}}
    set reference [dict get $b source_resource];::GX::interactiveDocumentResourceInfo $reference
    set sha [dict get $b source_sha256]
    if {$sha ne $exportSHA || [dict get $reference sha256] ne $sha} {error {Original canonical/resource/exported bytes do not share exact SHA}}
    set length [dict get $reference size_bytes]
    if {$length<84 || $length>4194304 ||
        [binary scan [::GX::interactiveDocumentResourceReadChunk $reference 0 84] @80iu triangles] != 1 ||
        $triangles<1 || $length != 84+50*$triangles} {
        error {The STL must be an original binary surface of at most 4 MiB with an exact triangle count.}
    }
    set state [dict create version 1 record_kind source_task dataset_id $dataset source_unit $sourceUnit unit_basis [dict get $units unit_basis] unit_declaration [dict get $units unit_declaration] expected_export_sha256 $exportSHA canonical_sha256 $sha dataset_revision [::GX::datasetRevisionToken $dataset] coordinate_factor 1 assumed_input_unit [dict get $b assumed_input_unit] source_resource $reference input_binding [dict remove $b source_resource]]
    validate $state
    set held [::GX::interactiveDocumentMetadata $document]
    ::GX::sessionWorkspaceUpdate $document $state $held
    set fresh [::GX::interactiveDocumentRead $document]
    if {[dict get $fresh payload source_resource sha256] ne $sha} {error {Typed retained Resource save/readback failed}}
    set status "Saved exact original STL resource in $document; SHA $sha; declared $sourceUnit, factor1; basis [dict get $units unit_basis]."
}
proc ::ELEC::SurfaceCheck::runtimeReady {} {
    variable root
    set f [::open [file join $root runtime tool_pins.json] r]
    try {set text [::read $f 1048577]} finally {::close $f}
    if {[string bytelength $text]>1048576} {error {Tool pin manifest exceeds bound}}
    set pins [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode $text]]
    if {[dict get $pins status] ne {READY_REVIEWED}} {error {Runtime manifest is not READY_REVIEWED; no preparation is admitted.}}
    if {[::GX::runtimeToolRequired elec_openfoam_surfacecheck] ne [dict get $pins executable]} {error {Configured executable differs from reviewed manifest}}
    return $pins
}
proc ::ELEC::SurfaceCheck::destination {} {
    set node [string trim [::GX::configurationGet elec.surfacecheck.node_id]]
    set session [string trim [::GX::configurationGet elec.surfacecheck.remote_session_id]]
    if {$node eq {local}} {return [dict create node_id local remote_session_id {} profile {}]}
    if {$node eq {auto} || ![regexp {^[A-Za-z][A-Za-z0-9_.-]*$} $node]} {error {Select explicit local or a configured compute node ID; auto fallback is not admitted}}
    set found 0
    set profile [string trim [::GX::configurationGet elec.surfacecheck.profile]]
    foreach entry [::GX::scientificExecutionNodeList] {
        if {[dict get $entry node_id] eq $node && [dict get $entry enabled]} {
            set found 1
            if {$profile eq {}} {set profile [dict get $entry profile_id]}
            break
        }
    }
    if {!$found} {error {Selected compute node is absent or disabled; no local fallback}}
    if {![regexp {^[A-Za-z0-9_.-]+$} $session]} {error {An explicit granted logical remote Session ID is required}}
    return [dict create node_id $node remote_session_id $session profile $profile]
}
proc ::ELEC::SurfaceCheck::prepare {} {
    variable document;variable state;variable prepared;variable preparedIdentity;variable preparedDestination;variable status
    discard
    if {$document eq {}} {error {Open or create a source task first.}}
    set rec [::GX::sessionWorkspaceGet $document];set state [dict get $rec payload];validate $state
    if {[dict get $state record_kind] ne {source_task} || [dict get $state dataset_id] eq {}} {error {Bind and save actual STL in a source task first}}
    set currentUnits [sourceUnits [dict get $state dataset_id] [dict get $state source_unit] [::GX::datasetPublicationV2DictDefault $state unit_declaration {}]]
    if {[dict get $currentUnits unit_basis] ne [::GX::datasetPublicationV2DictDefault $state unit_basis metadata] || [dict get $currentUnits source_unit] ne [dict get $state source_unit]} {error {Source unit metadata changed; explicitly rebind}}
    if {[::GX::datasetRevisionToken [dict get $state dataset_id]] ne [dict get $state dataset_revision]} {error {Dataset revision changed; explicitly rebind/review}}
    ::GX::interactiveDocumentResourceInfo [dict get $state source_resource]
    # Capture FRESH persisted owner receipt after source binding/save; never pre-save.
    set held [::GX::interactiveDocumentMetadata $document]
    set destination [destination]
    set opts [dict create node_id [dict get $destination node_id] document_id $document expected_generation [dict get $held generation] expected_revision [dict get $held revision] expected_sha256 [dict get $held sha256] dataset_sources [list [dict get $state dataset_id]]]
    if {[dict get $destination node_id] eq {local}} {
        runtimeReady
    } else {
        dict set opts remote_session_id [dict get $destination remote_session_id]
        set profile [dict get $destination profile]
        if {$profile ne {}} {dict set opts profile $profile}
    }
    set params [dict create expected_stl_sha256 [dict get $state canonical_sha256] source_unit [dict get $state source_unit] unit_basis [::GX::datasetPublicationV2DictDefault $state unit_basis metadata] unit_declaration [::GX::datasetPublicationV2DictDefault $state unit_declaration {}]]
    set prepared [::GX::scientificExecutionPrepare elec.openfoam.surfacecheck $params [dict create stl [dict get $state source_resource]] $opts]
    set preparedIdentity $held;set preparedDestination $destination
    set status "Prepared active source $document revision [dict get $held revision]; target [dict get $destination node_id]. NO Job yet. Submit is separate."
}
proc ::ELEC::SurfaceCheck::submit {} {
    variable prepared;variable preparedIdentity;variable preparedDestination;variable job;variable status;variable document
    if {$prepared eq {}} {error {Prepare and review first}}
    if {$preparedIdentity eq {} || $document ne [dict get $preparedIdentity id]} {discard;error {Active source changed after Prepare; prepare again explicitly}}
    set current [::GX::interactiveDocumentMetadata $document]
    foreach field {id generation revision sha256} {if {[dict get $current $field] ne [dict get $preparedIdentity $field]} {discard;error {Prepared source identity changed; preparation discarded}}}
    if {$preparedDestination ne [destination]} {discard;error {Execution target changed after Prepare; prepare again explicitly}}
    set sourceHeld $preparedIdentity;set targetHeld $preparedDestination
    set receipt [::GX::scientificExecutionSubmit $prepared];set prepared {};set preparedIdentity {};set preparedDestination {};set job [dict get $receipt job_id]
    set receiptState [dict create version 1 execution_node_id [dict get $targetHeld node_id] remote_session_id [dict get $targetHeld remote_session_id] compute_profile_id [dict get $targetHeld profile] record_kind job_receipt dataset_id {} source_unit [dict get $::ELEC::SurfaceCheck::state source_unit] source_task_id [dict get $sourceHeld id] source_task_revision [dict get $sourceHeld revision] source_task_generation [dict get $sourceHeld generation] source_task_sha256 [dict get $sourceHeld sha256] job_id $job provider_id [dict get $receipt provider_id] submission_state [dict get $receipt state]]
    if {[catch {::GX::sessionWorkspaceCreate elec_openfoam_surfacecheck [::GX::sessionWorkspaceAvailableName {SurfaceCheck Job receipt}] $receiptState} saved options]} {
        return -options $options "Job $job was accepted. Its Workspace receipt could not be saved: $saved"
    }
    set receiptId [dict get $saved workspace_id]
    # Do not edit source task after Submit: its captured revision guards remain valid.
    refresh
    set status "Submitted native Job $job; durable receipt $receiptId. Source task unchanged. Reopen receipt to Inspect, or use existing Jobs inspector. No scientific PASS implied."
}
proc ::ELEC::SurfaceCheck::inspect {} {
    variable job;variable status
    if {$job eq {}} {error {No submitted Job in this host; reconnect through existing Jobs inspector}}
    set result [::GX::scientificExecutionStatus $job]
    set status "Job $job · [dict get $result state]. See the diagnostics before interpreting the surface."
    ::GX::scriptJobDetailsWindow $job
}
proc ::ELEC::SurfaceCheck::close {} {
    variable window;catch {discard};destroy $window
}
proc ::ELEC::SurfaceCheck::dispatch {operation scene} {
    variable window;variable token;variable document;variable selectedDocument;variable state;variable prepared;variable preparedIdentity;variable job
    if {[winfo exists $window]} {
        if {$token ne [::GX::interactiveDocumentSessionToken]} {close} else {
            if {[dict exists $scene open_context workspace_id]} {openDocument [dict get $scene open_context workspace_id]}
            raise $window;return $window
        }
    }
    set token [::GX::interactiveDocumentSessionToken];set document {};set selectedDocument {};set state {};set prepared {};set preparedIdentity {};set job {}
    toplevel $window;wm title $window {OpenFOAM SurfaceCheck}
    wm protocol $window WM_DELETE_WINDOW ::ELEC::SurfaceCheck::close
    ttk::label $window.warn -text {Original canonical binary STL / explicit m or mm, coordinates unchanged. Reviewed pinned runtime; actual native evidence required. No physical CFD validation.} -wraplength 780
    pack $window.warn -fill x
    ttk::combobox $window.doc -state readonly -textvariable ::ELEC::SurfaceCheck::selectedDocument -width 80
    pack $window.doc -fill x
    ttk::label $window.activeLabel -text {Active OPENED document (selector changes alone do not open):};pack $window.activeLabel
    ttk::label $window.active -textvariable ::ELEC::SurfaceCheck::document;pack $window.active
    ttk::button $window.open -text {Open selected task / Job receipt} -command [list ::ELEC::SurfaceCheck::safe {::ELEC::SurfaceCheck::openDocument $::ELEC::SurfaceCheck::selectedDocument}];pack $window.open
    ttk::button $window.new -text {New task document} -command [list ::ELEC::SurfaceCheck::safe ::ELEC::SurfaceCheck::new];pack $window.new
    ttk::combobox $window.dataset -state readonly -textvariable ::ELEC::SurfaceCheck::dataset -width 80;pack $window.dataset -fill x
    ttk::label $window.unitlabel -text {Missing Dataset unit only: explicit original coordinate unit (m or mm)};pack $window.unitlabel
    ttk::combobox $window.unit -state readonly -values {{} m mm} -textvariable ::ELEC::SurfaceCheck::inputUnit;pack $window.unit -fill x
    ttk::label $window.unitnote -text {If missing unit: source/evidence for your explicit declaration (required)};pack $window.unitnote
    ttk::entry $window.unitdeclaration -textvariable ::ELEC::SurfaceCheck::unitDeclaration -width 80;pack $window.unitdeclaration -fill x
    ttk::label $window.hashlabel -text {Exact independently reviewed exported STL SHA256:};pack $window.hashlabel
    ttk::entry $window.hash -textvariable ::ELEC::SurfaceCheck::exportSHA -width 80;pack $window.hash -fill x
    foreach {id label command} {refresh {Refresh choices} refresh bind {Bind original source and save} bindSource prepare Prepare prepare submit Submit submit inspect {Inspect actual Job} inspect discard {Discard preparation} discard close Close close} {
        set callback [list ::ELEC::SurfaceCheck::safe ::ELEC::SurfaceCheck::$command];if {$id eq {close}} {set callback ::ELEC::SurfaceCheck::close}
        ttk::button $window.$id -text $label -command $callback;pack $window.$id -side top -fill x
    }
    ttk::label $window.status -textvariable ::ELEC::SurfaceCheck::status -wraplength 780;pack $window.status -fill x
    refresh
    if {[dict exists $scene open_context workspace_id]} {openDocument [dict get $scene open_context workspace_id]}
    return $window
}
::GX::modulePublicApiActivate elec.openfoam_surfacecheck OPENFOAM_SURFACECHECK_PROVIDER_API_v1
::GX::viewerBackendRegister elec_openfoam_surfacecheck ::ELEC::SurfaceCheck::dispatch
