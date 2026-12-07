# Script Bridge typed owner routes: project_experiment_management_v1.script_bridge_policy.json (exact source mapping, no added authority).
# SPDX-License-Identifier: GPL-3.0-or-later
# Additive organization/provenance, using existing Project, Manifest, Portable and Lifecycle authorities.
source [file join $::GX::scriptDir core tcl session_creation_transaction_v1.tcl]
proc ::GX::_sessionCreationPending {session} {
    if {![string match .gxtxt-create-* [file tail [file dirname $session]]]} {return 0}
    set state [_sessionCreationProbe [file normalize $session]]
    if {![dict get $state pending]} {return 0}
    if {![dict get $state owner_alive] || [dict get $state state] ni {reserved claimed}} {
        error "Incomplete Session creation requires explicit recovery: $session"
    }
    return 1
}
proc ::GX::_sessionCreationSavedState {} {
    set manifest {}
    if {$::GX::currentSession ne {}} {set manifest [sessionExperimentSnapshot]}
    return [dict create session $::GX::currentSession cfg [array get ::GX::cfg] module_cfg [array get ::GX::moduleCfg] manifest $manifest]
}
proc ::GX::_openCreatedSessionTarget {target} {
    variable sessionCreationOpenTarget
    set existed [info exists sessionCreationOpenTarget]
    if {$existed} {set previous $sessionCreationOpenTarget}
    set target [file normalize $target]
    set sessionCreationOpenTarget $target
    try {set opened [openSessionPath $target]} finally {
        if {$existed} {set sessionCreationOpenTarget $previous} else {unset -nocomplain sessionCreationOpenTarget}
    }
    if {$opened eq {} || $::GX::currentSession eq {} ||
        [file normalize $opened] ne $target || [file normalize $::GX::currentSession] ne $target} {
        error "Session output is preserved but final activation was not verified: $target"
    }
    return $target
}
proc ::GX::_sessionCreationOpen {record} {
    set target [_openCreatedSessionTarget [dict get $record target]]
    if {[dict get [_sessionCreationInspect $record] state] ne {promoted}} {
        error "Session output is preserved but final activation was not verified: $target"
    }
    return $target
}
proc ::GX::_sessionCreationRestore {saved root} {
    set previous [dict get $saved session]
    set authoritative {}
    if {$previous ne {}} {
        if {![file isfile [file join $previous metadata manifest.ini]]} {error "Previous Session is unavailable: $previous"}
        set ::GX::currentSession {}
        openSessionPath $previous
        if {[file normalize $::GX::currentSession] ne [file normalize $previous]} {error {Previous Session identity was not restored}}
        foreach key {experiment_id experiment_project_id experiment_project experiment_project_legacy experiment_name session_origin} {
            if {[info exists ::GX::cfg($key)]} {dict set authoritative $key $::GX::cfg($key)}
        }
    } else {defaults;loadModuleCatalog;set ::GX::currentSession {}}
    # Restore unsaved configuration through the established Manifest loader,
    # never by rolling back a possibly concurrently updated Project registry.
    if {[dict get $saved manifest] ne {}} {
        set fd [file tempfile snapshot [file join $root .gxtxt-creation-restore-]]
        try {
            fconfigure $fd -encoding utf-8 -translation lf
            puts -nonewline $fd [dict get $saved manifest]
            close $fd;set fd {}
            loadManifest $snapshot
        } finally {
            if {$fd ne {}} {close $fd}
            file delete -- $snapshot
        }
    }
    array unset ::GX::cfg *;array set ::GX::cfg [dict get $saved cfg]
    array unset ::GX::moduleCfg *;array set ::GX::moduleCfg [dict get $saved module_cfg]
    dict for {key value} $authoritative {set ::GX::cfg($key) $value}
    set ::GX::currentSession $previous
    updateSessionUi
    if {[llength [info commands winfo]] && [winfo exists .top.nb.exp]} {rebuildNativeExperimentGui}
    projectRefreshExperimentUi
}
proc ::GX::_sessionCreationFailure {message options record saved root} {
    if {$record ne {}} {
        if {[catch {set cleanup [_sessionCreationAbort $record]} issue]} {
            append message "\nCreation paths retained for recovery: [dict get $record stage] / [dict get $record target]\n$issue"
        } elseif {[dict get $cleanup state] in {aborted_retained promoted_retained}} {
            append message "\nPreserved Session output: [dict get $cleanup stage] / [dict get $cleanup target]"
        }
    }
    if {[catch {_sessionCreationRestore $saved $root} issue]} {append message "\nPrevious Session restoration failed: $issue"}
    return -options $options $message
}
namespace eval ::GX {variable projectTransactionDepth 0;variable projectTransactionDiagnostic {}}
proc ::GX::_projectJournal {} {return [file join [file dirname [projectRegistryPath]] project_transaction.json]}
proc ::GX::_projectTransactionHost {action args} {
    set python [auto_execok python3];if {$python eq {}} {set python [auto_execok python]}
    if {$python eq {}} {error {Project transaction recovery requires Python.}}
    return [exec {*}$python -B [file join $::GX::scriptDir core python project_transactions.py] $action [_projectJournal] [pid] {*}$args]
}
proc ::GX::_projectManifestSessions {paths} {
    set sessions {}
    foreach path $paths {
        set path [file normalize $path]
        if {[file tail $path] ne {manifest.ini} || [file tail [file dirname $path]] ne {metadata}} continue
        set session [file dirname [file dirname $path]]
        if {![file isdirectory $session] || [_sessionCreationPending $session]} continue
        lappend sessions $session
    }
    return [lsort -unique $sessions]
}
proc ::GX::_projectDatasetLeaseOpen {sessions {manifestJournal {}}} {
    set acquire {}
    foreach session $sessions {
        if {[info commands ::GX::datasetAuthorityActive] eq {}} {error {Dataset authority is not ready for Session persistence}}
        if {![datasetAuthorityActive $session]} {lappend acquire $session}
    }
    if {$acquire eq {}} {return {}}
    set python [runtimeToolRequired python]
    set command [list | $python -u [file join $::GX::scriptDir core python project_transactions.py] --dataset-lease]
    # Ordinary single-Session persistence may contend with the Catalog's
    # shared projection immediately after a Dataset commit. Drain that reader
    # using the original kernel lease. Preserve the nonblocking policy for
    # multi-participant operations or another locally held Dataset authority.
    if {[llength $sessions]==1 && [llength $acquire]==1 && ![datasetAuthorityActive]} {
        if {[llength [info commands ::GX::ScientificRead::guardSynchronous]]} {
            ::GX::ScientificRead::guardSynchronous [lindex $acquire 0]
        }
        lappend command --drain-readers
    }
    if {$manifestJournal ne {}} {
        set command [list | $python -u [file join $::GX::scriptDir core python project_transactions.py] \
            --project-manifest-lease $manifestJournal]
    }
    set channel [open [list {*}$command {*}$acquire] r+]
    fconfigure $channel -encoding utf-8 -translation lf -buffering line
    set ready {}
    if {[gets $channel ready]<0 || $ready ne {OK}} {
        set closeFailed [catch {close $channel} closeReason]
        if {$ready eq {RECOVERY_REQUIRED}} {error {Session organization recovery is pending. Reopen the Session in its original operational profile before saving.}}
        if {[string first "ERROR\t" $ready]==0} {error [encoding convertfrom utf-8 [binary decode base64 [lindex [split $ready \t] 1]]]}
        if {!$closeFailed && $ready eq {READ_DRAIN_TIMEOUT}} {
            return -code error -errorcode {GX DATASET READ_DRAIN_TIMEOUT} {Session persistence could not obtain the Dataset authority within its reader-drain safety deadline. Retry persistence after the active operation finishes.}
        }
        if {!$closeFailed && $ready eq {UNAVAILABLE}} {
            return -code error -errorcode {GX DATASET BUSY} {Another Dataset operation is active. Retry Session persistence after it finishes.}
        }
        if {$closeFailed} {error "Session persistence could not acquire the Dataset lease: $closeReason"}
        error {Session persistence received an invalid response from the Dataset lease helper.}
    }
    return $channel
}
proc ::GX::_projectDatasetLeaseClose {channel} {
    if {$channel eq {}} return
    catch {puts $channel QUIT;flush $channel;gets $channel}
    if {[catch {close $channel} message]} {
        set ::GX::projectTransactionDiagnostic [dict create phase lease_cleanup message $message]
    }
}
# Implicit acquisition saves can use the same helper for the Dataset lease
# and the existing Project begin/commit actions. The command scope is fixed to
# the leased Session Manifest and its original Project registry.
proc ::GX::_projectManifestLeaseRequest {lease action {bytes {}}} {
    puts $lease $action
    if {$action eq {replace}} {puts $lease [binary encode base64 -maxlen 0 $bytes]}
    flush $lease
    if {[gets $lease reply]>=0 && [regexp {^(OK|ERROR)\t([A-Za-z0-9+/=]+)$} $reply -> status encoded]} {
        set message [encoding convertfrom utf-8 [binary decode base64 $encoded]]
        if {$status eq {OK}} {return $message}
        error "Project transaction error: $message"
    }
    error {The Session Manifest transaction helper did not return a confirmed result.}
}
proc ::GX::_projectAtomic {paths script {moves {}} {reuseManifestHelper 0}} {
    variable projectTransactionDepth
    if {$projectTransactionDepth} {return [uplevel 1 $script]}
    set saved {};foreach a {projectCatalog projectMembership projectOrganization cfg} {dict set saved $a [array get ::GX::$a]}
    set arguments [lsort -unique [concat [list [projectRegistryPath]] $paths]]
    set sessions [_projectManifestSessions $paths]
    foreach {source target} $moves {
        if {[file isdirectory $source] && [file isfile [file join $source metadata manifest.ini]] && ![_sessionCreationPending $source]} {
            lappend sessions [file normalize $source]
        }
    }
    set sessions [lsort -unique $sessions]
    set journal {}
    if {$reuseManifestHelper && $moves eq {} && [llength $paths]==1 && [llength $sessions]==1 &&
        ![datasetAuthorityActive]} {set journal [_projectJournal]}
    set lease [_projectDatasetLeaseOpen $sessions $journal]
    if {$journal eq {}} {
        set request ::GX::_projectTransactionHost
        foreach session $sessions {lappend arguments --dataset-gate $session}
    } else {
        set request [list ::GX::_projectManifestLeaseRequest $lease]
        set arguments {}
    }
    if {$moves ne {}} {lappend arguments --move {*}$moves}
    set ::GX::projectTransactionDiagnostic {}
    try {
        {*}$request begin {*}$arguments
        incr projectTransactionDepth
        try {
            set result [uplevel 1 $script]
            set committed [{*}$request commit]
            if {$committed ne {committed}} {set ::GX::projectTransactionDiagnostic [dict create phase committed_cleanup message $committed]}
            return $result
        } on error {message options} {
            set durable [expr {![catch {_projectTransactionHost outcome} outcome] && $outcome eq {committed}}]
            set rollback [catch {_projectTransactionHost rollback} problem]
            if {$durable && [info exists result]} {
                set ::GX::projectTransactionDiagnostic [dict create phase committed_cleanup message $message cleanup $problem]
                return $result
            }
            dict for {a values} $saved {array unset ::GX::$a *;array set ::GX::$a $values}
            catch {projectRefreshExperimentUi};catch {updateSessionUi}
            if {$rollback} {append message "\nRollback requires recovery: $problem"}
            return -options $options $message
        } finally {incr projectTransactionDepth -1}
    } finally {_projectDatasetLeaseClose $lease}
}
proc ::GX::_projectIniWrite {path data} {
    set out {};set last {}
    dict for {full value} $data {
        if {![regexp {^(.+)\.([^.]+)$} $full -> section key]} {error "Invalid INI key '$full'."}
        if {$section ne $last} {append out "\n\[$section\]\n";set last $section}
        appendKV out $key $value
    }
    resourceLifecycleWriteBytes $path [encoding convertto utf-8 $out]
}
proc ::GX::_originUnknown {} {return [dict create version 1 creator_installation unknown created_at {} creation_kind unknown parent {} events {}]}
proc ::GX::_originCreate {kind {parent {}}} {
    return [dict create version 1 creator_installation [installationIdentityCurrent] created_at [projectTimestamp] creation_kind $kind parent $parent events {}]
}
proc ::GX::sessionOriginRead {{session {}}} {
    set session [_sessionInspectionRequire $session]
    set data [parseIni [file join $session metadata manifest.ini]]
    set origin [datasetPublicationV2DictDefault $data origin.definition {}]
    if {$origin eq {}} {return [_originUnknown]}
    if {[catch {dict size $origin}] || ![dict exists $origin creator_installation]} {error {Invalid declared Session origin.}}
    return $origin
}
# Compare Session namespace identity while retaining the existing ordered local
# import audit. No source pin, scientific provenance or Manifest is rewritten.
proc ::GX::_sessionOriginAuditExtensionMatches {previous current} {
    if {[catch {dict size $previous}] || [catch {dict size $current}]} {return 0}
    if {$previous eq $current} {return 1}
    set oldIdentity [dict remove $previous events];set newIdentity [dict remove $current events]
    if {[lsort [dict keys $oldIdentity]] ne [lsort [dict keys $newIdentity]]} {return 0}
    dict for {key value} $oldIdentity {if {[dict get $newIdentity $key] ne $value} {return 0}}
    if {[datasetPublicationV2DictDefault $current version {}] ne {1}} {return 0}
    set before [datasetPublicationV2DictDefault $previous events {}]
    set after [datasetPublicationV2DictDefault $current events {}]
    if {[catch {llength $before}] || [catch {llength $after}] || [llength $after]<[llength $before]} {return 0}
    for {set i 0} {$i<[llength $before]} {incr i} {if {[lindex $before $i] ne [lindex $after $i]} {return 0}}
    foreach event [lrange $after [llength $before] end] {
        if {[catch {dict size $event}] || [lsort [dict keys $event]] ne {at installation_id kind source_experiment_id source_project_id}} {return 0}
        if {[dict get $event kind] ne {import} || [dict get $event installation_id] eq {} || [dict get $event at] eq {}} {return 0}
        dict for {key value} $event {if {[regexp {[\x00\r\n]} $value]} {return 0}}
    }
    return 1
}
proc ::GX::projectOriginRead {id} {
    if {![projectExists $id]} {error "Unknown Project '$id'."}
    set origin [projectField $id origin {}]
    if {$origin eq {}} {return [_originUnknown]}
    return $origin
}
proc ::GX::projectDefaultId {} {return project-default-unassigned}
proc ::GX::projectEnsureDefault {} {
    projectEnsureRegistryLoaded
    set id [projectDefaultId]
    if {[projectExists $id]} {return $id}
    set storage [file join [file dirname [projectRegistryPath]] default_project]
    _projectAtomic [list [file join $storage project.ini]] {
        foreach {key value} [list id $id name {Default / Unassigned} description {Built-in organization for Sessions outside named Projects.} tags {} author {} storage_path $storage created_at [projectTimestamp] updated_at [projectTimestamp] origin [_originCreate project]] {set ::GX::projectCatalog($id,$key) $value}
        projectSaveRegistry;projectWriteMetadata $id
    }
    return $id
}
proc ::GX::_projectExperimentLink {eid} {
    projectEnsureRegistryLoaded
    set path [projectMembershipField $eid session_path {}]
    if {$path eq {} || ![file isdirectory $path]} {error "Experiment '$eid' has a missing recorded Session: $path"}
    set path [_sessionInspectionRequire $path]
    if {![file isdirectory [file join $path channels]]} {error {Recorded path is not a GX-TXT Session.}}
    set data [parseIni [file join $path metadata manifest.ini]]
    if {[datasetPublicationV2DictDefault $data project_link.experiment_id {}] ne $eid} {error {Recorded Experiment identity disagrees with the Session Manifest.}}
    return [dict create experiment_id $eid session $path project [projectMembershipField $eid project_id {}] \
        manifest_project [datasetPublicationV2DictDefault $data project_link.project_id {}]]
}
proc ::GX::_projectLinkMismatch {eid} {
    return -code error -errorcode [list GX PROJECT LINK_MISMATCH $eid] \
        {The Session Manifest and Projects tab list different Projects for this Experiment.}
}
proc ::GX::projectExperimentResolve {eid} {
    set link [_projectExperimentLink $eid]
    if {[dict get $link manifest_project] ne [dict get $link project]} {_projectLinkMismatch $eid}
    return [dict get $link session]
}

# Repair requires the recorded Session path and a matching stable Experiment ID.
proc ::GX::_projectExperimentLinkRepairPlan {eid} {
    set link [_projectExperimentLink $eid]
    set project [dict get $link project]
    if {![projectExists $project]} {error {The Project recorded in this profile is unavailable. Use the profile that owns the Project.}}
    if {[dict get $link manifest_project] eq $project} {error {The link already matches. Retry the original action.}}
    return [dict merge $link [dict create project_name [projectField $project name]]]
}
proc ::GX::_projectExperimentLinkRepair {plan} {
    set eid [dict get $plan experiment_id]
    set path [dict get [_projectExperimentLinkRepairPlan $eid] session]
    set manifest [file join $path metadata manifest.ini]
    set project [dict get $plan project]
    _projectAtomic [list $manifest] {
        projectLoadRegistry
        if {[_projectExperimentLinkRepairPlan $eid] ne $plan} {
            error {The Session or its Project changed. Review the repair again.}
        }
        set data [parseIni $manifest]
        dict set data project_link.api_version 1
        dict set data project_link.project_id $project
        dict set data experiment.project [dict get $plan project_name]
        _projectIniWrite $manifest $data
    }
    if {$::GX::currentSession eq $path} {
        set ::GX::cfg(experiment_project_id) $project
        set ::GX::cfg(experiment_project) [dict get $plan project_name]
        projectRefreshExperimentUi
        updateSessionUi
    }
    return $path
}
proc ::GX::projectExperimentReassign {eid projectId {expectedProject {}}} {
    if {![projectExists $projectId]} {error "Unknown Project '$projectId'."}
    set session [projectExperimentResolve $eid];set manifest [file join $session metadata manifest.ini]
    set priorProject [projectMembershipField $eid project_id]
    # Dialogs capture stable identity, not a row number. Reject a stale source
    # rather than moving an Experiment that changed membership after selection.
    if {$expectedProject ne {} && $priorProject ne $expectedProject} {error {Experiment membership changed. Reopen Move to Project.}}
    if {$priorProject eq $projectId} {return $projectId}
    _projectAtomic [list $manifest] {
        set data [parseIni $manifest]
        dict set data project_link.project_id $projectId
        # Legacy free text is recoverable even after default reassignment.
        dict set data experiment.project [projectField $projectId name]
        _projectIniWrite $manifest $data
        projectAssociateExperiment $projectId $eid $session [datasetPublicationV2DictDefault $data experiment.name [file tail $session]]
    }
    if {$::GX::currentSession eq $session} {
        set ::GX::cfg(experiment_project_id) $projectId;set ::GX::cfg(experiment_project) [projectField $projectId name]
        projectRefreshExperimentUi;updateSessionUi
    }
    return $projectId
}
proc ::GX::projectExperimentRename {eid name} {
    set name [string trim $name]
    if {$name eq {} || [regexp {[\r\n]} $name]} {error {Enter a nonempty single-line Session/Experiment name.}}
    set session [projectExperimentResolve $eid];set manifest [file join $session metadata manifest.ini]
    _projectAtomic [list $manifest] {
        set data [parseIni $manifest];dict set data experiment.name $name
        _projectIniWrite $manifest $data
        projectAssociateExperiment [projectMembershipField $eid project_id] $eid $session $name
    }
    if {$::GX::currentSession eq $session} {set ::GX::cfg(experiment_name) $name;updateSessionUi;projectRefreshExperimentUi}
    return $eid
}

# Project registry organization, not Dataset namespaces or filesystem paths.
# All writes use the existing journal, lock and registry. Group membership is
# registry-authoritative; only cross-Project moves update the Session link.
proc ::GX::projectOrganizationApiInfo {} {
    # Lists/catalog/capture are inert registry projections and are shared
    # Script Bridge operations. These exact mutations require host organization
    # authority across Projects/Sessions, absent from a Session-bound script.
    set hostOnly [dict create \
        projectNamespaceCreate {Creates an installation-wide Project namespace, outside the runtime Session; the script context has no global organization-write grant.} \
        projectNamespaceRename {Renames an installation-wide namespace shared by unrelated Projects; a Session script has no global namespace-write grant.} \
        projectNamespaceDelete {Deletes a global namespace and reassigns every registered Project using it; the current script cannot authorize those other Projects.} \
        projectNamespaceAssign {Changes organization of an arbitrary registered Project, which need not own the current Session; no target-Project write authority is transported.} \
        projectSessionNamespaceCreate {Mutates the selected Project registry independently of the current Session; scripts have no target-Project organization-write receipt.} \
        projectSessionNamespaceRename {Renames a namespace shared by other Sessions in a selected Project; Session execution does not grant their organization rights.} \
        projectSessionNamespaceDelete {Deletes a namespace and changes membership of all affected Experiments, including unopened Sessions; current-Session authority is insufficient.} \
        projectSessionNamespaceAssign {Rewrites Project membership and a selected Experiment's manifest, potentially outside the runtime Session; an expected generation is a stale-state guard, not permission.} \
        projectOrganizationMove {Dispatches a global Project or cross-Session Experiment move from a drag capture; its generation/target strings do not grant host organization-write authority.}]
    return [dict create api_id PROJECT_API_v1 api_version 1 schema gxtxt.project_organization.v1 \
        operations {projectNamespaceList projectNamespaceCreate projectNamespaceRename projectNamespaceDelete projectNamespaceAssign projectSessionNamespaceList projectSessionNamespaceCreate projectSessionNamespaceRename projectSessionNamespaceDelete projectSessionNamespaceAssign projectOrganizationCatalog projectOrganizationCapture projectOrganizationMove} \
        identity stable generation_guard required_for_drag physical_relocation 0 owner PROJECT_EXPERIMENT_MANAGEMENT_API_v1 script_host_only $hostOnly]
}
proc ::GX::projectOrganizationGeneration {} {projectEnsureRegistryLoaded;return $::GX::projectOrganization(generation)}
proc ::GX::projectNamespaceList {} {projectEnsureRegistryLoaded;return $::GX::projectOrganization(namespaces)}
proc ::GX::projectSessionNamespaceList {project} {
    if {![projectExists $project]} {error {Unknown Project.}}
    return [projectField $project session_namespaces {}]
}
proc ::GX::_projectOrganizationName {name definitions {except {}}} {
    set name [string trim $name]
    if {$name eq {} || [string length $name]>160 || [regexp {[\r\n\x00-\x1f]} $name]} {error {Enter a single-line namespace name of 1–160 characters.}}
    if {[string tolower $name] in {{ungrouped} {ungrouped projects} {default / unassigned}}} {error {That name is reserved for a built-in destination.}}
    dict for {id value} $definitions {
        if {$id ne $except && [string equal -nocase $value $name]} {error {A namespace with that name already exists in this parent.}}
    }
    return $name
}
proc ::GX::_projectOrganizationTransaction {expected script {paths {}}} {
    return [_projectAtomic $paths {
        projectLoadRegistry
        if {$expected ne {} && $expected ne [projectOrganizationGeneration]} {error {Organization changed; refresh and select the source again.}}
        set result [uplevel 1 $script]
        incr ::GX::projectOrganization(generation)
        projectSaveRegistry
        set result
    }]
}
proc ::GX::_projectOrganizationNamespaceWrite {kind parent id operation name expected} {
    return [_projectOrganizationTransaction $expected {
        if {$kind eq {project}} {set definitions [projectNamespaceList]} else {
            if {$parent eq [projectDefaultId]} {error {Default / Unassigned has no named Session namespaces.}}
            set definitions [projectSessionNamespaceList $parent]
        }
        if {$operation ne {create} && ![dict exists $definitions $id]} {error {Unknown namespace.}}
        switch $operation {
            create {
                set name [_projectOrganizationName $name $definitions]
                set id [format %s-%s-%s [expr {$kind eq {project} ? {pns} : {sns}}] [pid] [clock microseconds]]
                dict set definitions $id $name
            }
            rename {dict set definitions $id [_projectOrganizationName $name $definitions $id]}
            delete {
                dict unset definitions $id
                if {$kind eq {project}} {
                    foreach p [projectIds] {if {[projectField $p namespace_id {}] eq $id} {set ::GX::projectCatalog($p,namespace_id) {}}}
                } else {
                    foreach rec [projectListExperiments $parent] {
                        set eid [dict get $rec experiment_id]
                        if {[dict get $rec session_namespace] eq $id} {set ::GX::projectMembership($eid,session_namespace) {}}
                    }
                }
            }
            default {error {Unknown namespace operation.}}
        }
        if {$kind eq {project}} {set ::GX::projectOrganization(namespaces) $definitions} else {set ::GX::projectCatalog($parent,session_namespaces) $definitions}
        set id
    }]
}
proc ::GX::projectNamespaceCreate {name {expected {}}} {
    # Host-only: creation writes global organization, not current-Session data.
    return [_projectOrganizationNamespaceWrite project {} {} create $name $expected]
}
proc ::GX::projectNamespaceRename {id name {expected {}}} {
    # Host-only: a global namespace may be shared by unrelated Projects.
    return [_projectOrganizationNamespaceWrite project {} $id rename $name $expected]
}
proc ::GX::projectNamespaceDelete {id {expected {}}} {
    # Host-only: deletion changes all Projects assigned to this global namespace.
    return [_projectOrganizationNamespaceWrite project {} $id delete {} $expected]
}
proc ::GX::projectSessionNamespaceCreate {parent name {expected {}}} {
    # Host-only: parent Project organization is outside a script's Session grant.
    return [_projectOrganizationNamespaceWrite session $parent {} create $name $expected]
}
proc ::GX::projectSessionNamespaceRename {parent id name {expected {}}} {
    # Host-only: other Sessions share this target Project's namespace identity.
    return [_projectOrganizationNamespaceWrite session $parent $id rename $name $expected]
}
proc ::GX::projectSessionNamespaceDelete {parent id {expected {}}} {
    # Host-only: deletion reassigns every affected Experiment, including unopened Sessions.
    return [_projectOrganizationNamespaceWrite session $parent $id delete {} $expected]
}
proc ::GX::projectNamespaceAssign {project namespace {expected {}}} {
    # Host-only: an arbitrary Project target has no Session-script write receipt.
    return [_projectOrganizationTransaction $expected {
        if {![projectExists $project]} {error {Unknown Project.}}
        if {$project eq [projectDefaultId]} {error {Default / Unassigned cannot be grouped.}}
        if {$namespace ne {} && ![dict exists [projectNamespaceList] $namespace]} {error {Unknown Project namespace.}}
        set ::GX::projectCatalog($project,namespace_id) $namespace
        set project
    }]
}
proc ::GX::projectSessionNamespaceAssign {eid destination namespace {expectedProject {}} {expectedGeneration {}}} {
    # Host-only: this can rewrite another Session's manifest and global membership.
    # Expected IDs/generation reject stale state; they do not grant target rights.
    # Capture the preimage path before acquiring the original transaction lock;
    # refuse a concurrently replaced identity rather than journal another path.
    set session [projectExperimentResolve $eid]
    return [_projectOrganizationTransaction $expectedGeneration {
        if {![projectExists $destination]} {error {Unknown destination Project.}}
        if {$namespace ne {} && ![dict exists [projectSessionNamespaceList $destination] $namespace]} {error {Unknown destination Session namespace.}}
        if {[projectExperimentResolve $eid] ne $session} {error {Session identity changed; refresh the source.}}
        if {$expectedProject ne {} && [projectMembershipField $eid project_id] ne $expectedProject} {error {Experiment membership changed; select the source again.}}
        projectExperimentReassign $eid $destination $expectedProject
        set ::GX::projectMembership($eid,session_namespace) $namespace
        set eid
    } [list [file join $session metadata manifest.ini]]]
}
proc ::GX::projectOrganizationCapture {node} {
    set capture [dict create schema gxtxt.project_organization_drag.v1 generation [projectOrganizationGeneration] node $node]
    if {[string match ex:* $node]} {
        set eid [string range $node 3 end]
        if {[projectMembershipField $eid experiment_id {}] eq {}} {error {Unknown Experiment.}}
        dict set capture kind experiment;dict set capture id $eid
        dict set capture project [projectMembershipField $eid project_id]
        dict set capture namespace [projectMembershipField $eid session_namespace {}]
    } elseif {[projectExists $node]} {
        if {$node eq [projectDefaultId]} {error {Default / Unassigned is protected and cannot be moved.}}
        dict set capture kind project;dict set capture id $node
        dict set capture namespace [projectField $node namespace_id {}]
    } else {error {Select a Project or Experiment to move.}}
    return $capture
}
proc ::GX::projectOrganizationMove {capture target} {
    # Host-only: a captured drag describes global/cross-Session organization;
    # inert capture and target values do not authorize changing those owners.
    if {[dict get $capture schema] ne {gxtxt.project_organization_drag.v1}} {error {Invalid organization drag.}}
    if {[dict get $capture kind] eq {project}} {
        if {![string match pn:* $target]} {error {Drop a Project onto a Project namespace.}}
        return [projectNamespaceAssign [dict get $capture id] [string range $target 3 end] [dict get $capture generation]]
    }
    if {[regexp {^sn:([^:]+):(.*)$} $target -> project namespace]} {
    } elseif {[projectExists $target]} {set project $target;set namespace {}} else {error {Drop an Experiment onto a Project or its Session namespace.}}
    return [projectSessionNamespaceAssign [dict get $capture id] $project $namespace [dict get $capture project] [dict get $capture generation]]
}
proc ::GX::projectOrganizationCatalog {{query {}}} {
    if {!$::GX::projectTransactionDepth && [file exists [_projectJournal]]} {error {An organization writer is active; retry after it commits or recovers.}}
    projectEnsureRegistryLoaded
    set query [string tolower [string trim $query]];set rows {};set parents {};set all {}
    dict set all pn: [dict create parent {} kind project_namespace name {Ungrouped Projects} id {} project {}]
    dict for {id name} [projectNamespaceList] {dict set all pn:$id [dict create parent {} kind project_namespace name $name id $id project {}]}
    foreach project [projectIds] {
        set ns [projectField $project namespace_id {}]
        if {![dict exists $all pn:$ns]} {set ns {}}
        set parent [expr {$project eq [projectDefaultId] ? {} : "pn:$ns"}]
        dict set all $project [dict create parent $parent kind project name [projectField $project name] id $project project $project tags [projectField $project tags] description [projectField $project description]]
        dict set all sn:$project: [dict create parent $project kind session_namespace name Ungrouped id {} project $project]
        dict for {id name} [projectSessionNamespaceList $project] {dict set all sn:$project:$id [dict create parent $project kind session_namespace name $name id $id project $project]}
    }
    # Single registry scan. This query never opens a Session or scientific file.
    foreach key [array names ::GX::projectMembership *,experiment_id] {
        set eid $::GX::projectMembership($key);set p [projectMembershipField $eid project_id]
        if {![dict exists $all $p]} continue
        set ns [projectMembershipField $eid session_namespace {}]
        if {![dict exists $all sn:$p:$ns]} {set ns {}}
        dict set all ex:$eid [dict create parent sn:$p:$ns kind experiment name [projectMembershipField $eid experiment_name] id $eid project $p]
    }
    set counts {}
    dict for {node row} $all {
        if {[dict get $row kind] eq {project} && [dict get $row parent] ne {}} {dict incr counts [dict get $row parent]}
        if {[dict get $row kind] eq {experiment}} {dict incr counts [dict get $row project];dict incr counts [dict get $row parent]}
    }
    dict for {node row} $all {dict set all $node count [datasetPublicationV2DictDefault $counts $node 0]}
    if {$query eq {}} {return [dict create generation [projectOrganizationGeneration] rows $all]}
    dict for {node row} $all {
        set haystack [string tolower [dict values $row]]
        if {[string first $query $haystack]<0} continue
        dict set rows $node $row
        # Include descendants of a matching container and all ancestry.
        dict set parents $node 1
    }
    dict for {node row} $all {
        set chain {};set p $node
        while {$p ne {}} {lappend chain $p;set p [dict get $all $p parent]}
        set keep 0;foreach p $chain {if {[dict exists $parents $p]} {set keep 1;break}}
        if {$keep} {foreach p $chain {dict set rows $p [dict get $all $p]}}
    }
    return [dict create generation [projectOrganizationGeneration] rows $rows]
}
# Existing public detach contracts become a nondestructive reassignment to Default.
proc ::GX::projectDetachExperiment {experimentId} {return [projectExperimentReassign $experimentId [projectEnsureDefault]]}
proc ::GX::projectDetachCurrentExperiment {} {return [projectDetachExperiment [projectEnsureCurrentExperimentId]]}
proc ::GX::projectAssociateCurrentExperiment {projectId} {
    set session [_sessionInspectionRequire];set eid [projectEnsureCurrentExperimentId]
    set manifest [file join $session metadata manifest.ini]
    _projectAtomic [list $manifest] {
        set data [parseIni $manifest]
        if {[datasetPublicationV2DictDefault $data project_link.project_id {}] eq {} && ![dict exists $data project_link.legacy_project]} {dict set data project_link.legacy_project [datasetPublicationV2DictDefault $data experiment.project {}]}
        dict set data project_link.experiment_id $eid;dict set data project_link.project_id $projectId
        dict set data experiment.project [projectField $projectId name]
        _projectIniWrite $manifest $data
        projectAssociateExperiment $projectId $eid $session [datasetPublicationV2DictDefault $data experiment.name [file tail $session]]
    }
    set ::GX::cfg(experiment_project_id) $projectId;set ::GX::cfg(experiment_project) [projectField $projectId name]
    set ::GX::cfg(experiment_project_legacy) [datasetPublicationV2DictDefault $data project_link.legacy_project {}]
    projectRefreshExperimentUi
    return $projectId
}
proc ::GX::_projectEncounterSession {session} {
    if {[_sessionCreationPending $session]} {return {}}
    set manifest [file join $session metadata manifest.ini]
    # Legacy channels-only Sessions have no organizational identity to enroll.
    # Keep normal opening read-only until the existing Save owner writes one.
    if {![file isfile $manifest]} {
        if {$::GX::currentSession eq $session} {
            # An absent identity must not inherit the previous Session's ID or
            # origin. The ordinary Save transaction will issue a fresh ID.
            foreach key {experiment_id experiment_project_id experiment_project experiment_project_legacy session_origin} {set ::GX::cfg($key) {}}
            set ::GX::cfg(experiment_name) [file tail $session]
            projectRefreshExperimentUi
            updateSessionUi
        }
        return {}
    }
    set identity [_projectAtomic [list $manifest] {_projectEncounterLink $session $manifest}]
    if {$::GX::currentSession eq $session} {
        set ::GX::cfg(experiment_id) [dict get $identity eid]
        set ::GX::cfg(experiment_project_id) [dict get $identity project]
        set ::GX::cfg(experiment_name) [dict get $identity name]
        set ::GX::cfg(experiment_project_legacy) [dict get $identity legacy]
        projectRefreshExperimentUi
        updateSessionUi
    }
    return [dict get $identity eid]
}

proc ::GX::_projectEncounterLink {session manifest} {
    # Every encounter, including reopen/restoration, uses fresh registry
    # state while holding the existing short writer transaction.
    projectLoadRegistry
    set data [parseIni $manifest]
    set project [datasetPublicationV2DictDefault $data project_link.project_id {}]
    set eid [datasetPublicationV2DictDefault $data project_link.experiment_id {}]
    set recorded [projectMembershipField $eid session_path {}]
    if {$recorded ne {} && [file normalize $recorded] ne [file normalize $session] && [file exists $recorded]} {
        error {Experiment ID collision: use Portable Import to create an independent organizational identity.}
    }
    set registered [projectMembershipField $eid project_id {}]
    if {$registered ne {} && $registered ne $project} {_projectLinkMismatch $eid}
    # Opening under a different profile preserves a named Project link.
    if {$project ne {} && ![projectExists $project] && $project ne [projectDefaultId]} {
        return [dict create eid $eid project $project \
            name [datasetPublicationV2DictDefault $data experiment.name [file tail $session]] \
            legacy [datasetPublicationV2DictDefault $data project_link.legacy_project {}]]
    }
    if {$eid eq {}} {set eid [experimentGenerateId]}
    if {$project eq {} || $project eq [projectDefaultId]} {set project [projectEnsureDefault]}
    set updated $data
    dict set updated project_link.api_version 1
    dict set updated project_link.project_id $project
    dict set updated project_link.experiment_id $eid
    if {![dict exists $data project_link.legacy_project]} {
        dict set updated project_link.legacy_project [datasetPublicationV2DictDefault $data experiment.project {}]
    }
    if {$updated ne $data} {_projectIniWrite $manifest $updated}
    set name [datasetPublicationV2DictDefault $updated experiment.name [file tail $session]]
    projectAssociateExperiment $project $eid $session $name
    dict create eid $eid project $project name $name legacy [datasetPublicationV2DictDefault $updated project_link.legacy_project {}]
}

# The synchronization callback is used inside legacy opening. Propagate through
# our outer controller below so errors are never silently swallowed by that chain.
proc ::GX::projectSynchronizeCurrentExperiment {} {projectRefreshExperimentUi}
namespace eval ::GX::ProjectSessionLease {variable channel {};variable path {}}
proc ::GX::_projectSessionLeaseAcquire {path} {
    set command [list [runtimeToolRequired python] -B [_sessionPortableHelper] hold-session $path]
    set channel [open [list | {*}$command 2>@1] r+]
    if {[gets $channel ready]<0 || $ready ne {OK}} {
        catch {close $channel}
        error "The Session lifecycle owner could not be admitted: $ready"
    }
    return $channel
}
proc ::GX::_projectSessionLeaseRelease {} {
    variable ::GX::ProjectSessionLease::channel
    variable ::GX::ProjectSessionLease::path
    if {$channel ne {}} {
        set prior $channel;set channel {};set path {}
        catch {puts $prior X;flush $prior}
        catch {close $prior}
    }
}
proc ::GX::_projectSessionLeaseChanged {name index operation} {
    if {$::GX::ProjectSessionLease::path ne {} &&
        (![info exists ::GX::currentSession] || $::GX::currentSession ne $::GX::ProjectSessionLease::path)} {
        _projectSessionLeaseRelease
    }
}
rename ::GX::openSessionPath ::GX::openSessionPath_before_projects083
proc ::GX::openSessionPath {path} {
    set path [file normalize $path]
    if {![file isdirectory $path]} {return [openSessionPath_before_projects083 $path]}
    set lease [_projectSessionLeaseAcquire $path]
    try {
        # Refuse cross-linked identities before replacing the active Session.
        set manifest [file join $path metadata manifest.ini]
        if {[file isfile $manifest]} {
            set data [parseIni $manifest]
            set eid [datasetPublicationV2DictDefault $data project_link.experiment_id {}]
            set recorded [projectMembershipField $eid session_path {}]
            if {$eid ne {} && $recorded ne {} && [file normalize $recorded] ne $path && [file exists $recorded]} {
                error {Experiment ID collision: independent copies must use Portable Import.}
            }
            set project [projectMembershipField $eid project_id {}]
            if {$eid ne {} && $project ne {} &&
                $project ne [datasetPublicationV2DictDefault $data project_link.project_id {}]} {_projectLinkMismatch $eid}
        }
        set result [openSessionPath_before_projects083 $path]
        if {$::GX::currentSession eq $path} {
            if {$lease ne {}} {
                _projectSessionLeaseRelease
                set ::GX::ProjectSessionLease::channel $lease
                set ::GX::ProjectSessionLease::path $path
                set lease {}
            }
            _projectEncounterSession $path
        }
        return $result
    } finally {
        if {$lease ne {} && [info exists ::GX::currentSession] && $::GX::currentSession eq $path} {
            # The underlying owner can discover a late read failure after
            # setting the new Session. Keep that live path protected as well.
            _projectSessionLeaseRelease
            set ::GX::ProjectSessionLease::channel $lease
            set ::GX::ProjectSessionLease::path $path
            set lease {}
        }
        if {$lease ne {}} {
            catch {puts $lease X;flush $lease}
            catch {close $lease}
        }
    }
}
trace add variable ::GX::currentSession {write unset} ::GX::_projectSessionLeaseChanged
rename ::GX::defaults ::GX::defaults_before_projects083
proc ::GX::defaults {} {defaults_before_projects083;set ::GX::cfg(session_origin) {};projectEnsureDefault}
rename ::GX::manifestStringV2 ::GX::manifestStringV2_before_projects083
proc ::GX::manifestStringV2 {} {
    set out [manifestStringV2_before_projects083]
    set origin [expr {[info exists ::GX::cfg(session_origin)] ? $::GX::cfg(session_origin) : {}}]
    # An existing object's persisted origin wins over configuration-only loads.
    # Creation uses the issued origin only before its first authoritative Manifest.
    if {$::GX::currentSession ne {} && [file isfile [file join $::GX::currentSession metadata manifest.ini]]} {
        set stored [parseIni [file join $::GX::currentSession metadata manifest.ini]]
        set origin [datasetPublicationV2DictDefault $stored origin.definition {}]
    }
    if {$origin ne {}} {append out "\n\[origin\]\n";appendKV out api_version 1;appendKV out definition $origin}
    return $out
}
rename ::GX::loadManifestV2 ::GX::loadManifestV2_before_projects083
proc ::GX::loadManifestV2 {path} {
    set result [loadManifestV2_before_projects083 $path]
    set data [parseIni $path];set ::GX::cfg(session_origin) [datasetPublicationV2DictDefault $data origin.definition {}]
    return $result
}
rename ::GX::makeSession ::GX::makeSession_before_projects083
proc ::GX::makeSession {} {
    # Note-directory initialization may persist a Manifest; issue creation state
    # before that first write, keeping a fresh ID already reserved by New Session.
    set ::GX::cfg(session_origin) [_originCreate session_experiment]
    set eid [expr {[info exists ::GX::cfg(experiment_id)] ? $::GX::cfg(experiment_id) : {}}]
    if {$eid eq {} || [projectMembershipField $eid session_path {}] ne {}} {set ::GX::cfg(experiment_id) [experimentGenerateId]}
    if {[projectCurrentId] eq {}} {set ::GX::cfg(experiment_project_id) [projectEnsureDefault]}
    if {[string trim $::GX::cfg(session_name)] ne {}} {set ::GX::cfg(experiment_name) $::GX::cfg(session_name)}
    set result [makeSession_before_projects083]
    if {[string trim $::GX::cfg(experiment_name)] eq {}} {set ::GX::cfg(experiment_name) [file tail $result]}
    return $result
}

# Current Manifest persistence keeps membership in the same recoverable transaction.
proc ::GX::_projectReusableAssociation {session experimentId recorded persisted} {
    expr {$recorded ne {} && $recorded eq $persisted &&
        [projectMembershipField $experimentId experiment_id {}] eq $experimentId &&
        [projectMembershipField $experimentId session_path {}] eq $session &&
        [projectMembershipField $experimentId experiment_name {}] eq $::GX::cfg(experiment_name) &&
        [projectMembershipField $experimentId associated_at {}] ne {}}
}
proc ::GX::_projectPersistManifestAssociation {session path {reuseAssociation 0}} {
    projectLoadRegistry
    set experimentId [projectEnsureCurrentExperimentId]
    set stored [expr {[file isfile $path] ? [parseIni $path] : {}}]
    _projectValidateManifestAssociation $stored $experimentId $session
    set recorded [projectMembershipField $experimentId project_id {}]
    set persisted [datasetPublicationV2DictDefault $stored project_link.project_id {}]
    if {$recorded ne {} && $persisted ne $recorded && [dict exists $stored project_link.experiment_id]} {
        _projectLinkMismatch $experimentId
    }
    if {$recorded eq {} && $persisted ne {} && ![projectExists $persisted] && $persisted ne [projectDefaultId]} {
        # Save scientific configuration while preserving the original Project.
        set ::GX::cfg(experiment_project_id) $persisted
        set ::GX::cfg(experiment_project) [datasetPublicationV2DictDefault $stored experiment.project {}]
        return $experimentId
    }
    if {$recorded ne {} && $persisted ne {}} {
        if {![projectExists $recorded]} {error {The Project recorded in this profile is unavailable.}}
        # Project moves have a dedicated writer. A configuration Save retains
        # a move already committed by a peer, including its current display name.
        set ::GX::cfg(experiment_project_id) $recorded
        set ::GX::cfg(experiment_project) [projectField $recorded name]
    } else {
        set known [expr {$recorded ne {} ? $recorded : $persisted}]
        if {$known ne {} && $known ne [projectCurrentId]} {
            error {The recorded Project membership has changed. Reopen the Session before saving.}
        }
        if {[projectCurrentId] eq {}} {set ::GX::cfg(experiment_project_id) [projectEnsureDefault]}
    }
    # The original Project journal now owns both paths. A Manifest edit can
    # keep the exact Project entry when its saved association still agrees.
    if {$reuseAssociation && [_projectReusableAssociation $session $experimentId $recorded $persisted]} {
        return $experimentId
    }
    return [projectAssociateExperiment [projectCurrentId] $experimentId $session $::GX::cfg(experiment_name)]
}
proc ::GX::_projectAcquisitionManifestString {path sourceIni} {
    # Use the same scoped input as the managed Acquisition loader. The
    # serializers may ask for origin and compatibility sections separately.
    # Release the scoped input after serialization. The callers retain
    # their existing lock and byte checks before accepting any save.
    set path [file normalize $path]
    set saved [info exists ::GX::AcquisitionManaged::manifestSnapshot]
    if {$saved} {set prior $::GX::AcquisitionManaged::manifestSnapshot}
    set ::GX::AcquisitionManaged::manifestSnapshot [list $path $sourceIni]
    try {
        return [manifestString]
    } finally {
        if {$saved} {
            set ::GX::AcquisitionManaged::manifestSnapshot $prior
        } else {
            unset -nocomplain ::GX::AcquisitionManaged::manifestSnapshot
        }
    }
}

proc ::GX::_projectReplaceAcquisitionManifest {session path} {
    variable cfg
    variable projectTransactionDepth
    if {![info exists cfg(experiment_id)]} {return 0}
    set id $cfg(experiment_id)
    set project [projectCurrentId]
    if {$projectTransactionDepth || [datasetAuthorityActive] || $id eq {} || $project eq {} ||
        ![_projectReusableAssociation $session $id $project $project]} {return 0}
    set saved [array get cfg]
    set committed 0
    set lease [_projectDatasetLeaseOpen [list $session] [_projectJournal]]
    set ::GX::projectTransactionDiagnostic {}
    try {
        if {[_projectManifestLeaseRequest $lease prepare-replace] ne {ready}} {return 0}
        _plotVariantRequireManifestSave
        projectLoadRegistry
        set stored [parseIni $path]
        _projectValidateManifestAssociation $stored $id $session
        set recorded [projectMembershipField $id project_id {}]
        set persisted [datasetPublicationV2DictDefault $stored project_link.project_id {}]
        if {[datasetPublicationV2DictDefault $stored project_link.experiment_id {}] ne $id ||
            ![_projectReusableAssociation $session $id $recorded $persisted] ||
            ![projectExists $recorded]} {return 0}
        set cfg(experiment_project_id) $recorded
        set cfg(experiment_project) [projectField $recorded name]
        _datasetNamespacePrepareManifestWrite $path
        set bytes [encoding convertto utf-8 [_projectAcquisitionManifestString $path $stored]]
        if {[_projectManifestLeaseRequest $lease replace $bytes] ne {committed}} {
            error {The Session Manifest replacement was not confirmed.}
        }
        set committed 1
        set snapshot [_plotVariantWrittenManifestSnapshot $path]
    } on error {message options} {
        if {!$committed} {array unset cfg *;array set cfg $saved}
        return -options $options $message
    } finally {_projectDatasetLeaseClose $lease}
    _plotVariantRememberWrittenManifest $snapshot
    return 1
}
# An implicit save after acquisition need not drain Catalog readers or open a
# Project undo journal when it can prove that neither resource needs updating.
proc ::GX::_projectAcquisitionManifestCurrent {session path} {
    variable cfg
    variable plotVariantManifestSnapshot
    variable projectTransactionDepth
    variable scriptDir
    set journal [_projectJournal]
    set registry [projectRegistryPath]
    set project [projectCurrentId]
    set experiment [expr {[info exists cfg(experiment_id)] ? $cfg(experiment_id) : {}}]
    if {$projectTransactionDepth || [datasetAuthorityActive] || $project eq {} ||
        $experiment eq {} || [file exists $journal]} {return 0}
    set channel {}
    try {
        # Reject edited configurations before starting even a read helper.
        # The public writer has already reconciled its Graph snapshot.
        set stamp [_plotVariantManifestStamp $path]
        if {$stamp eq {} ||
            [datasetPublicationV2DictDefault $plotVariantManifestSnapshot stamp {}] ne $stamp} {return 0}
        # These fields already come from the checked Manifest snapshot. A
        # mismatch proves the full serialization could not elide the write.
        # Matching fields still require the usual byte and Project checks.
        set savedFields [datasetPublicationV2DictDefault $plotVariantManifestSnapshot acquisition_fields {}]
        foreach {key desired} [list acquisition.module_id $cfg(acquisition_module) \
            acquisition.input_csv $cfg(input_csv) experiment.name $cfg(experiment_name) \
            generic_csv_batch.enabled $::GX::genericCsvBatchEnabled generic_csv_batch.count $::GX::genericCsvBatchCount] {
            if {[dict exists $savedFields $key] && [dict get $savedFields $key] ne $desired} {return 0}
        }
        set stored [parseIni $path]
        set bytes [encoding convertto utf-8 [_projectAcquisitionManifestString $path $stored]]
        if {[resourceLifecycleReadBytes $path] ne $bytes || [_plotVariantManifestStamp $path] ne $stamp} {return 0}
        set command [list | [runtimeToolRequired python] -u \
            [file join $scriptDir core python dataset_authority.py] $session --shared-read]
        set channel [open $command r+]
        fconfigure $channel -encoding utf-8 -translation lf -buffering line
        if {[gets $channel ready]<0 || $ready ne {OK}} {return 0}
        if {[_plotVariantManifestStamp $path] ne $stamp || [file exists $journal]} {return 0}

        set projectStamp [_plotVariantManifestStamp $registry]
        if {$projectStamp eq {}} {return 0}
        set saved [parseIni $registry 1]
        set member experiment.$experiment
        foreach {field expected} [list experiment_id $experiment project_id $project \
            session_path $session experiment_name $cfg(experiment_name)] {
            if {![dict exists $saved $member.$field] || [dict get $saved $member.$field] ne $expected} {return 0}
        }
        if {[datasetPublicationV2DictDefault $saved $member.associated_at {}] eq {} ||
            [datasetPublicationV2DictDefault $saved project.$project.id {}] ne $project ||
            [datasetPublicationV2DictDefault $saved project.$project.name {}] ne $cfg(experiment_project)} {return 0}

        # Confirm both persisted resources while the same read fence is held.
        # A writer or any recovery requirement retains the original save path.
        if {[resourceLifecycleReadBytes $path] ne $bytes ||
            [_plotVariantManifestStamp $path] ne $stamp ||
            [_plotVariantManifestStamp $registry] ne $projectStamp ||
            [file exists $journal]} {return 0}
        _datasetAuthorityChannelRequest $channel CONFIRM_READ {}
        _datasetNamespacePrepareManifestWrite $path
        return 1
    } on error {message options} {
        return 0
    } finally {
        if {$channel ne {}} {
            catch {puts $channel QUIT;flush $channel}
            catch {close $channel}
        }
    }
}
rename ::GX::writeManifest ::GX::writeManifest_before_projects083
proc ::GX::writeManifest {path {elideUnchanged 0}} {
    return [_projectWriteManifest $path 0 $elideUnchanged]
}
proc ::GX::_projectWriteConfiguration {path} {
    return [_projectWriteManifest $path 1]
}
proc ::GX::_projectWriteManifest {path saveNotebook {elideUnchanged 0}} {
    if {$::GX::currentSession ne {} && [_sessionCreationPending $::GX::currentSession]} {
        resourceLifecycleWriteBytes $path [encoding convertto utf-8 [manifestString]]
        _plotVariantRememberWrittenManifest [_plotVariantWrittenManifestSnapshot $path]
        return {}
    }
    if {$::GX::currentSession ne {} && [file normalize $path] eq [file join $::GX::currentSession metadata manifest.ini]} {
        _plotVariantRequireManifestSave
        set protected [list $path]
        if {$saveNotebook} {lappend protected {*}[_experimentConfigurationNotePaths $::GX::currentSession]}
        if {$elideUnchanged && !$saveNotebook &&
            [_projectAcquisitionManifestCurrent [file normalize $::GX::currentSession] $path]} {return {}}
        set reuseManifestHelper [expr {$elideUnchanged && !$saveNotebook}]
        if {$reuseManifestHelper && [_projectReplaceAcquisitionManifest [file normalize $::GX::currentSession] $path]} {
            return {}
        }
        _projectAtomic $protected {
            _plotVariantRequireManifestSave
            _datasetNamespacePrepareManifestWrite $path
            _projectPersistManifestAssociation $::GX::currentSession $path $reuseManifestHelper
            if {$saveNotebook} {set notebook [_experimentPersistConfigurationNotes $::GX::currentSession]}
            set state [manifestString]
            resourceLifecycleWriteBytes $path [encoding convertto utf-8 $state]
            set snapshot [_plotVariantWrittenManifestSnapshot $path]
        } {} $reuseManifestHelper
        if {$saveNotebook} {set ::GX::experimentNotebookBase [list $::GX::currentSession $notebook]}
        _plotVariantRememberWrittenManifest $snapshot
        return {}
    }
    set state [manifestString]
    resourceLifecycleWriteBytes $path [encoding convertto utf-8 $state]
    return {}
}
rename ::GX::sessionPersistenceCommit ::GX::sessionPersistenceCommit_before_projects083
proc ::GX::sessionPersistenceCommit {} {
    set session [_sessionInspectionRequire];set path [file join $session metadata manifest.ini]
    _plotVariantRequireManifestSave
    set result [_projectAtomic [list $path] {
        _plotVariantRequireManifestSave
        _datasetNamespacePrepareManifestWrite $path
        _projectPersistManifestAssociation $session $path
        set receipt [sessionPersistenceCommit_before_projects083]
        set snapshot [_plotVariantWrittenManifestSnapshot $path]
        set receipt
    }]
    _plotVariantRememberWrittenManifest $snapshot
    return $result
}
proc ::GX::projectExportExperiment {eid archive} {return [sessionPortableExport [projectExperimentResolve $eid] $archive]}
proc ::GX::projectImportExperiment {projectId archive destination} {
    if {![projectExists $projectId]} {error {Select an existing receiving Project.}}
    set destination [file normalize $destination]
    if {[file exists $destination]} {error {Import destination already exists; it will never be overwritten.}}
    foreach registeredProject [projectIds] {
        foreach record [projectListExperiments $registeredProject] {
            set owned [dict get $record session_path]
            if {$owned ne {} && [_datasetDeletePathWithin $destination $owned]} {error {Import destination must be outside every existing registered Session.}}
        }
    }
    set stage [file join [file dirname $destination] .gxtxt-import-[file tail $destination]-[pid]-[clock clicks]]
    set result [sessionPortableStageImport $archive $destination $stage]
    try {
        set manifest [file join $stage metadata manifest.ini];set data [parseIni $manifest]
        set origin [sessionOriginRead $stage]
        set sourceEid [datasetPublicationV2DictDefault $data project_link.experiment_id {}]
        set sourceProject [datasetPublicationV2DictDefault $data project_link.project_id {}]
        set eid [experimentGenerateId]
        dict lappend origin events [dict create kind import installation_id [installationIdentityCurrent] at [projectTimestamp] source_experiment_id $sourceEid source_project_id $sourceProject]
        dict set data origin.api_version 1;dict set data origin.definition $origin
        dict set data project_link.api_version 1;dict set data project_link.experiment_id $eid;dict set data project_link.project_id $projectId
        dict set data project_link.imported_experiment_id $sourceEid;dict set data project_link.imported_project_id $sourceProject
        dict set data experiment.project [projectField $projectId name]
        _projectAtomic [list $manifest] {
            _projectIniWrite $manifest $data
            projectAssociateExperiment $projectId $eid $destination [datasetPublicationV2DictDefault $data experiment.name [file tail $destination]]
            file rename -- $stage $destination
        } [list $stage $destination]
    } on error {message options} {
        # Only the uniquely owned private import staging is removed on failure.
        if {[file exists $stage]} {file delete -force -- $stage}
        return -options $options $message
    }
    dict set result session $destination;dict set result destination $destination
    dict set result experiment_id $eid;dict set result project_id $projectId;dict set result origin $origin
    return $result
}
rename ::GX::sessionPortableImport ::GX::sessionPortableImport_before_projects083
proc ::GX::sessionPortableImport {archive destination} {return [projectImportExperiment [projectEnsureDefault] $archive $destination]}
proc ::GX::projectExperimentUpdateFromZip {eid archive} {
    if {$::GX::projectTransactionDepth} {error {Finish the active Project transaction before updating a Session.}}
    set destination [projectExperimentResolve $eid]
    if {$::GX::currentSession eq $destination} {error {Close the current Session before updating it from a Portable archive.}}
    set archive [file normalize $archive]
    set project [projectMembershipField $eid project_id]
    set parent [file dirname $destination]
    set serial "[pid]-[clock clicks]"
    set stage [file join $parent .gxtxt-update-stage-$serial]
    set recoveryRoot [file join $parent .gxtxt-updated-sessions]
    set recovery [file join $recoveryRoot "[file tail $destination]-$serial"]
    set owner 0;set cleanup 1
    try {
        set staged [sessionPortableStageImport $archive $destination $stage 1]
        set diagnostics [dict get $staged diagnostics]
        foreach key {missing_plugins version_differences external_dependencies} {
            if {[llength [dict get $diagnostics $key]]} {
                error "Session update has unresolved or different dependencies: [dict get $diagnostics $key]"
            }
        }
        file mkdir $recoveryRoot
        _projectTransactionHost begin-update $destination $stage $recovery
        set owner 1
        projectLoadRegistry
        if {[projectExperimentResolve $eid] ne $destination || [projectMembershipField $eid project_id] ne $project} {
            error {Project membership changed while staging the Session update.}
        }
        set command [list [runtimeToolRequired python] -B [_sessionPortableHelper] update $archive \
            [dict get $staged archive_sha256] [_projectJournal] [pid] $destination [installationIdentityCurrent] $eid $project [scriptJobRoot]]
        set result [_sessionPortableParseOutput [exec {*}$command 2>@1]]
        set owner 0
        catch {projectGuiRefresh}
        return $result
    } on error {message options} {
        if {$owner && [catch {_projectTransactionHost rollback} recoveryError]} {
            set cleanup 0
            append message "\nPreserved staging for recovery: $stage\n$recoveryError"
        }
        if {[dict exists $options -errorcode] && [lindex [dict get $options -errorcode] 0] eq {CHILDSTATUS} &&
            [lindex [dict get $options -errorcode] 2] == 3} {
            dict set options -errorcode {GX SESSION LINEAGE REFUSED}
        }
        return -options $options $message
    } finally {
        if {$cleanup && [file isdirectory $stage] && [file type $stage] eq {directory}} {
            file delete -force -- $stage
        }
    }
}
proc ::GX::projectExperimentDelete {eid} {
    set session [projectExperimentResolve $eid]
    return [resourceLifecycleDeleteSession $session]
}
# Preserve Resource Lifecycle checks, add reversible quarantine before membership
# commit so a failed deletion never destroys part of the scientific Session.
rename ::GX::resourceLifecycleDeleteSession ::GX::resourceLifecycleDeleteSession_before_projects083
proc ::GX::resourceLifecycleDeleteSession {path} {
    set info [resourceLifecycleSessionInspect $path];set path [dict get $info path]
    set recoveryRoot [file join [file dirname $path] .gxtxt-deleted-sessions];file mkdir $recoveryRoot
    set recovery [file join $recoveryRoot [file tail $path]-[clock clicks]]
    _projectAtomic {} {
        file rename -- $path $recovery
        foreach id [projectIds] {
            foreach record [projectListExperiments $id] {
                if {[dict get $record session_path] eq $path} {
                    set eid [dict get $record experiment_id]
                    foreach key [array names ::GX::projectMembership "$eid,*"] {unset ::GX::projectMembership($key)}
                }
            }
        }
        projectSaveRegistry
    } [list $path $recovery]
    if {$::GX::currentSession eq $path} {
        set root $::GX::cfg(output_root);set export $::GX::cfg(export_dir)
        if {[llength [info commands winfo]]} {catch {sessionInstrumentCloseNotes}}
        set ::GX::currentSession {}
        defaults;loadModuleCatalog
        set ::GX::cfg(output_root) $root;set ::GX::cfg(export_dir) $export
        updateSessionUi
        catch {refreshNativeInstrumentationGui};catch {refreshNativeVariablesGui}
        catch {sessionFileExplorerPopulate};catch {refreshResults};catch {refreshGraphs};catch {scriptAnalysisRefresh}
    }
    dict set info recovery_path $recovery
    catch {projectGuiRefresh};return $info
}
rename ::GX::resourceLifecycleDeleteProject ::GX::resourceLifecycleDeleteProject_before_projects083
proc ::GX::resourceLifecycleDeleteProject {id} {
    if {$id eq [projectDefaultId]} {error {The built-in Default / Unassigned Project cannot be deleted.}}
    set info [resourceLifecycleProjectInspect $id]
    if {[dict get $info unexpected_resources] ne {}} {error {Resolve unclassified Project resources before deletion.}}
    set records [projectListExperiments $id];set paths [list [file join [projectStoragePath $id] project.ini]]
    foreach record $records {lappend paths [file join [projectExperimentResolve [dict get $record experiment_id]] metadata manifest.ini]}
    _projectAtomic $paths {
        foreach record $records {projectExperimentReassign [dict get $record experiment_id] [projectEnsureDefault]}
        foreach key [array names ::GX::projectCatalog "$id,*"] {unset ::GX::projectCatalog($key)}
        incr ::GX::projectOrganization(generation)
        projectSaveRegistry
        set metadata [lindex $paths 0];if {[file exists $metadata]} {file delete -- $metadata}
    }
    catch {projectRefreshExperimentUi};return $info
}
rename ::GX::projectUpdate ::GX::projectUpdate_before_projects083
proc ::GX::projectUpdate {id fields} {
    if {$id eq [projectDefaultId]} {error {The built-in Default Project metadata is managed by CORE.}}
    return [_projectAtomic [list [file join [projectStoragePath $id] project.ini]] {projectUpdate_before_projects083 $id $fields}]
}
rename ::GX::projectAssociateExperiment ::GX::projectAssociateExperiment_before_projects083
proc ::GX::_projectValidateManifestAssociation {data experimentId sessionPath} {
    set savedId [datasetPublicationV2DictDefault $data project_link.experiment_id {}]
    if {$savedId ne {} && $savedId ne $experimentId} {error {Experiment identity disagrees with Session Manifest.}}
    set prior [projectMembershipField $experimentId session_path {}]
    if {$prior ne {} && [file normalize $prior] ne [file normalize $sessionPath] && [file exists $prior]} {error {Experiment ID collision.}}
}
proc ::GX::projectAssociateExperiment {projectId experimentId sessionPath experimentName} {
    if {[_sessionCreationPending $sessionPath]} {return $experimentId}
    if {![projectExists $projectId]} {error "Unknown Project '$projectId'."}
    if {$::GX::projectTransactionDepth} {return [projectAssociateExperiment_before_projects083 $projectId $experimentId $sessionPath $experimentName]}
    set manifest [file join $sessionPath metadata manifest.ini]
    if {![file isfile $manifest]} {error {Persist a valid Session Manifest before associating its Experiment.}}
    return [_projectAtomic [list $manifest] {
        projectLoadRegistry
        set data [parseIni $manifest]
        _projectValidateManifestAssociation $data $experimentId $sessionPath
        if {[datasetPublicationV2DictDefault $data project_link.project_id {}] eq {} && ![dict exists $data project_link.legacy_project]} {dict set data project_link.legacy_project [datasetPublicationV2DictDefault $data experiment.project {}]}
        dict set data project_link.api_version 1;dict set data project_link.experiment_id $experimentId;dict set data project_link.project_id $projectId
        _projectIniWrite $manifest $data
        projectAssociateExperiment_before_projects083 $projectId $experimentId $sessionPath $experimentName
    }]
}
rename ::GX::projectSessionsRoot ::GX::projectSessionsRoot_before_projects083
proc ::GX::projectSessionsRoot {id {prepare 1}} {
    if {$id eq [projectDefaultId] && [info exists ::GX::cfg(output_root)] && [string trim $::GX::cfg(output_root)] ne {}} {
        set root [file normalize $::GX::cfg(output_root)]
        if {$prepare} {file mkdir $root}
        return $root
    }
    return [projectSessionsRoot_before_projects083 $id $prepare]
}
rename ::GX::createNewSession ::GX::createNewSession_before_projects083
proc ::GX::createNewSession {name {projectId {}} {copyDocumentation 1}} {
    tailcall ::GX::createNewSession_before_projects083 $name $projectId $copyDocumentation
}

rename ::GX::loadManifest ::GX::loadManifest_before_projects083
proc ::GX::loadManifest {path} {
    set current [file join $::GX::currentSession metadata manifest.ini]
    set configurationOnly [expr {$::GX::currentSession ne {} && [file isfile $current] && [file normalize $path] ne [file normalize $current]}]
    if {$configurationOnly} {set authoritative [parseIni $current]}
    set result [loadManifest_before_projects083 $path]
    set data [parseIni $path]
    if {$configurationOnly} {
        set data $authoritative
        foreach {key field fallback} [list experiment_id project_link.experiment_id {} experiment_project_id project_link.project_id {} experiment_project_legacy project_link.legacy_project {} experiment_project experiment.project {} experiment_name experiment.name [file tail $::GX::currentSession]] {
            set ::GX::cfg($key) [datasetPublicationV2DictDefault $data $field $fallback]
        }
    }
    set ::GX::cfg(session_origin) [datasetPublicationV2DictDefault $data origin.definition {}]
    return $result
}
# Startup recovery precedes the first Project registry load.
::GX::_projectTransactionHost recover

# Read-only inspection belongs to the existing Project/Session authority, not Tk.
proc ::GX::projectExperimentInspect {eid} {
    set path [projectExperimentResolve $eid]
    set summary [sessionInspectionSummary $path];set data [parseIni [file join $path metadata manifest.ini]]
    set counts {};set used {};set diagnostics {};set datasets {}
    foreach id [sessionInspectionDatasetIds $path] {
        set d [sessionInspectionDataset $id $path]
        set type [datasetPublicationV2DictDefault $d kind unknown];set format [datasetPublicationV2DictDefault $d format unknown]
        dict incr counts "$type / $format"
        set owner [datasetPublicationV2DictDefault $d source_module {}]
        if {$owner ne {}} {lappend used $owner}
        if {[catch {sessionInspectionDatasetLocation $id $path} problem]} {lappend diagnostics "Dataset $id: $problem";dict set d availability Missing} else {dict set d availability {Present; integrity not checked}}
        dict set d dataset_id $id;lappend datasets $d
    }
    set configured {}
    foreach key [dict keys $data] {if {[regexp {^module_config\.(.+)\.[^.]+$} $key -> mid]} {lappend configured $mid}}
    set enabled [splitList [datasetPublicationV2DictDefault $data module_state.enabled {}]]
    set run [splitList [datasetPublicationV2DictDefault $data module_state.run {}]]
    set scripts [scriptRegistryList session $path]
    set documents [sessionInspectionMarkdownDocuments $path]
    return [dict create experiment_id $eid project_id [projectMembershipField $eid project_id] session_path $path summary $summary origin [sessionOriginRead $path] datasets $datasets dataset_counts $counts configured_modules [lsort -unique $configured] enabled_modules $enabled run_modules $run used_modules [lsort -unique $used] used_evidence {Dataset source_module records only; other execution history unknown} scripts $scripts markdown_documents $documents diagnostics $diagnostics]
}
proc ::GX::projectExperimentDocumentRead {eid relative expectedSha} {
    if {[string tolower [file extension $relative]] ne {.md}} {error {Select a Markdown document.}}
    set resource [sessionInspectionResolveResource $relative [projectExperimentResolve $eid] $expectedSha]
    if {[dict get $resource size_bytes]>2097152} {error {Document exceeds the 2 MiB preview limit.}}
    return [noteReadUtf8 [dict get $resource path]]
}
