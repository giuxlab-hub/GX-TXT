# SPDX-License-Identifier: GPL-3.0-or-later
# Additive original-owner context identity. This does not import declarations
# or replace Mathematics schema2's existing typed context comparison.
namespace eval ::GX::UnitRegistryContext {
    variable projection urn:gxtxt:units:projection:registry-context:v1
    variable fields {label description owner_plugin canonical_unit conversion_kind scale offset to_canonical from_canonical}
}
proc ::GX::_unitRegistryContextFail {kind message} {
    return -code error -errorcode [list GXTXT UnitRegistryContext $kind] $message
}
proc ::GX::_unitRegistryContextBoundText {value totalName} {
    upvar 1 $totalName total
    if {[string length $value]>1048576} {_unitRegistryContextFail Limit {Unit context text exceeds its UTF-8 carrier bound}}
    set count [string length [encoding convertto utf-8 $value]]
    if {$count>1048576} {_unitRegistryContextFail Limit {Unit context text exceeds 1 MiB of UTF-8}}
    incr total $count
    if {$total>16777216} {_unitRegistryContextFail Limit {Unit context exceeds the mathematical carrier bound}}
}
proc ::GX::_unitRegistryContextTyped {context} {
    variable ::GX::UnitRegistryContext::fields
    if {[catch {dict size $context} count] || $count>4096 || [llength $context]!=2*$count} {
        _unitRegistryContextFail Type {Unit context must contain at most 4096 unique exact symbols}
    }
    set total 0
    dict for {symbol declaration} $context {
        if {$symbol eq {}} {_unitRegistryContextFail Type {Unit context symbols must be nonempty}}
        _unitRegistryContextBoundText $symbol total
        if {[catch {dict size $declaration} size] || [llength $declaration]!=2*$size || [lsort [dict keys $declaration]] ne [lsort $fields]} {
            _unitRegistryContextFail Type {Unit context definition differs from the closed original nine-field contract}
        }
        foreach key $fields {_unitRegistryContextBoundText [dict get $declaration $key] total}
    }
    return [::GX::nativeWorkspaceEncode {map {map text}} $context]
}
proc ::GX::_unitRegistryContextFingerprint {context} {
    variable ::GX::UnitRegistryContext::projection
    set typed [_unitRegistryContextTyped $context]
    set wrapper [list object [dict create projection_id [list text $projection] api_id [list text UNIT_REGISTRY_API_v1] api_version [list int 1] context $typed]]
    set json [::GX::nativeWorkspaceJsonEncode $wrapper]
    return [::GX::workspaceNative mathematical_json_sha256 [encoding convertto utf-8 $json]]
}
proc ::GX::unitRegistryContextCapture {} {
    variable ::GX::UnitRegistryContext::projection
    variable ::GX::UnitRegistryContext::fields
    set symbols [unitRegistryList]
    if {[llength $symbols]>4096 || [llength [lsort -unique $symbols]]!=[llength $symbols]} {
        _unitRegistryContextFail Limit {Original Unit Registry context is excessive or contains duplicate symbols}
    }
    set context {}
    foreach symbol $symbols {
        set definition [unitRegistryDefinition $symbol]
        if {![dict exists $definition symbol] || [dict get $definition symbol] ne $symbol} {
            _unitRegistryContextFail Identity {Original Unit Registry definition identity changed during capture}
        }
        if {[lsort [dict keys $definition]] ne [lsort [linsert $fields 0 symbol]]} {
            _unitRegistryContextFail Version {Original Unit Registry definition requires a new context contract version}
        }
        dict set context $symbol [dict remove $definition symbol]
    }
    return [dict create schema gxtxt.unit_registry.context.v1 projection_id $projection api_id UNIT_REGISTRY_API_v1 api_version 1 context $context fingerprint_sha256 [_unitRegistryContextFingerprint $context]]
}
proc ::GX::unitRegistryContextCheck {snapshot} {
    variable ::GX::UnitRegistryContext::projection
    set keys {schema projection_id api_id api_version context fingerprint_sha256}
    if {[catch {dict size $snapshot} count] || [llength $snapshot]!=2*$count || [lsort [dict keys $snapshot]] ne [lsort $keys]} {
        _unitRegistryContextFail Type {Unit context snapshot has missing, duplicate or unknown fields}
    }
    if {[dict get $snapshot schema] ne {gxtxt.unit_registry.context.v1} || [dict get $snapshot projection_id] ne $projection || [dict get $snapshot api_id] ne {UNIT_REGISTRY_API_v1} || [dict get $snapshot api_version] ne {1}} {
        _unitRegistryContextFail Version {Unsupported Unit Registry context identity}
    }
    set claimed [dict get $snapshot fingerprint_sha256]
    if {![regexp {^[0-9a-f]{64}$} $claimed] || [_unitRegistryContextFingerprint [dict get $snapshot context]] ne $claimed} {
        _unitRegistryContextFail Integrity {Unit context fingerprint differs from its exact declarations}
    }
    set current [unitRegistryContextCapture]
    if {[dict get $current fingerprint_sha256] ne $claimed} {
        _unitRegistryContextFail Changed {Original active Unit Registry context changed; revalidate the scientific source}
    }
    return [dict create matched 1 fingerprint_sha256 $claimed identity_only 1]
}
