# Register the fixed publication client only for an explicit Mathematics Workspace request.
# SPDX-License-Identifier: GPL-3.0-or-later
proc registerFormalChart {here framework session expectedDevice expectedInode} {
    set ::argv {}
    uplevel #0 [list source [file join $framework gxtxt_pipeline.tcl]]
    ::GX::configurationLoad
    file stat $session identity
    if {$identity(dev) ne $expectedDevice || $identity(ino) ne $expectedInode} {
        error {The original Session directory changed before registration.}
    }
    set sourceFile [file normalize [file join $here .. lib formal_chart_job.py]]
    set installed [::GX::scriptRegistryReadChosenSource $sourceFile]
    set hash [dict get $installed sha256]
    if {$hash ne {55bfe99df72d2e3241167514d1980302182571ea95aa4026fbbf827e2b3955ff}} {
        error {The installed formal chart client changed.}
    }
    set id formal_chart_[string range $hash 0 23]
    set reference session:$id
    set required {MATHEMATICAL_MODEL_PROVIDER_API_v1@1}
    if {![file exists [::GX::scriptRegistryPath session $id $session]]} {
        if {[catch {::GX::scriptRegistrySave session $id {Create formal chart Function} \
                [dict get $installed source] [dict create language Python required_apis $required] $session} reason] &&
            ![file exists [::GX::scriptRegistryPath session $id $session]]} {error $reason}
    }
    file stat $session beforeRead
    if {$beforeRead(dev) ne $expectedDevice || $beforeRead(ino) ne $expectedInode} {error {The original Session changed before registry verification.}}
    set m [::GX::scriptRegistryDescribe $reference $session]
    file stat $session afterRead
    if {$afterRead(dev) ne $expectedDevice || $afterRead(ino) ne $expectedInode} {error {The original Session changed during registry verification.}}
    if {[dict get $m sha256] ne $hash || [dict get $m language] ne {Python} ||
        [dict get $m kind] ne {script} || [dict get $m explicit_apis] ne $required} {
        error {The registered formal chart client differs from the installed version.}
    }
    set expected {}
    foreach key {sha256 revision record_sha256 owner_context} {dict set expected expected_$key [dict get $m $key]}
    return [dict create reference $reference expected_script $expected]
}
set here [file dirname [file normalize [info script]]]
if {[catch {set result [registerFormalChart $here {*}$argv]} reason]} {
    puts [dict create ok 0 error $reason]
    exit 1
}
puts [dict create ok 1 result $result]
