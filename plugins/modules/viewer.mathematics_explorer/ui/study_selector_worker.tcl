# SPDX-License-Identifier: GPL-3.0-or-later
# Read-only capability hint for the Study selector. Scientific admission and
# evaluation remain with the original managed Function Job.
proc studySelectorRead {framework session device inode id {second {}}} {
    set ::argv {}
    uplevel #0 [list source [file join $framework gxtxt_pipeline.tcl]]
    ::GX::configurationLoad
    set session [::GX::_sessionInspectionRequire $session]
    file stat $session identity
    if {$identity(dev) ne $device || $identity(ino) ne $inode} {error {The Session directory changed.}}
    set ::GX::currentSession $session
    if {$second ne {}} {
        if {$id eq $second} {error {A pair requires distinct fitted Function identities.}}
        set ids [list $id $second]
        set revisions [::GX::datasetAuthorityTransaction $session ::GX::_datasetRevisionPairOwned $session $ids]
        file stat $session identity
        if {$identity(dev) ne $device || $identity(ino) ne $inode} {error {The Session directory changed.}}
        return [dict create dataset_ids $ids revisions $revisions]
    }
    set captured [::GX::FunctionObject::_captureRead $session $id]
    ::GX::_nativeWorkspaceLibraryRequire
    set typed [::GX::nativeWorkspaceJsonDecode [::GX::workspaceNative mathematical_carrier_decode [dict get $captured bytes]]]
    set source [::GX::nativeWorkspaceDecode $typed]
    set provider [dict get $source provider provider_id]
    set policy [dict get $source evaluation_policy]
    set sampleable [expr {{evaluate} in [dict get $policy operations] && [dict get $policy precision_intent] eq {binary64}}]
    if {[string length $provider] > 256} {error {Invalid Function provider identity.}}
    file stat $session identity
    if {$identity(dev) ne $device || $identity(ino) ne $inode} {error {The Session directory changed.}}
    set hint [dict create dataset_id $id provider_id $provider sampleable $sampleable revision [dict get $captured revision]]
    if {$provider eq {function.piecewise_real_v1}} {
        dict set hint bounded_extrema [expr {$sampleable && {bounded_piecewise_extrema} in [dict get $policy operations]}]
    }
    return $hint
}
if {[llength $argv] ni {5 6}} {puts [dict create ok 0 error {Invalid Study selector request.}];exit 1}
if {[catch {set result [studySelectorRead {*}$argv]} reason]} {
    puts [dict create ok 0 error [string range $reason 0 1023]]
    exit 1
}
puts [dict create ok 1 result $result]
