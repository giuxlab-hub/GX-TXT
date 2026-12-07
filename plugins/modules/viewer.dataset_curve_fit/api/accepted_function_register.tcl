# Register the fixed publication client only for an explicit Fitter request.
# SPDX-License-Identifier: GPL-3.0-or-later
proc registerAcceptedFunction {here framework session expectedDevice expectedInode} {
    set ::argv {}
    uplevel #0 [list source [file join $framework gxtxt_pipeline.tcl]]
    ::GX::configurationLoad
    file stat $session identity
    if {$identity(dev) ne $expectedDevice || $identity(ino) ne $expectedInode} {
        error {The original Session directory changed before registration.}
    }
    set sourceFile [file normalize [file join $here .. lib accepted_function_job.py]]
    set installed [::GX::scriptRegistryReadChosenSource $sourceFile]
    set hash [dict get $installed sha256]
    if {$hash ne {555befc585d3a59520742e3c9b202e7c2eca1ffd5070a946123799e560ae2d0d}} {
        error {The installed accepted Function client changed.}
    }
    set id fitter_accepted_function_[string range $hash 0 23]
    set reference session:$id
    set required {MATHEMATICAL_MODEL_PROVIDER_API_v1@1;NUMERIC_API_v1@1;CANONICAL_DATASET_API_v2@2}
    if {![file exists [::GX::scriptRegistryPath session $id $session]]} {
        if {[catch {::GX::scriptRegistrySave session $id {Publish accepted fit as Function} \
                [dict get $installed source] [dict create language Python required_apis $required] $session} reason] &&
            ![file exists [::GX::scriptRegistryPath session $id $session]]} {error $reason}
    }
    set m [::GX::scriptRegistryDescribe $reference $session]
    if {[dict get $m sha256] ne $hash || [dict get $m language] ne {Python} ||
        [dict get $m kind] ne {script} || [dict get $m explicit_apis] ne $required} {
        error {The registered accepted Function client differs from the installed version.}
    }
    set expected {}
    foreach key {sha256 revision record_sha256 owner_context} {dict set expected expected_$key [dict get $m $key]}
    return [dict create reference $reference expected_script $expected]
}
set here [file dirname [file normalize [info script]]]
if {[catch {set result [registerAcceptedFunction $here {*}$argv]} reason]} {
    puts [dict create ok 0 error $reason]
    exit 1
}
puts [dict create ok 1 result $result]
