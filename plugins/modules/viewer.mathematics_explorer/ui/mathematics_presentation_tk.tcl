# SPDX-License-Identifier: GPL-3.0-or-later
# User defaults and the optional Workspace view share the same validated layout schema.
namespace eval ::GX::MathematicsPresentation {
    variable field viewers.mathematics_explorer.presentation
    variable notice {}
}

proc ::GX::MathematicsPresentation::defaults {} {
    return [dict create schema 1 tabs {graphs 1 algebra 1 study 1} \
        panels {inspector 1 functions 1 parameters 1 domain 1 formula 1 palette 1 details 1 history 1} \
        active graphs sash 0.38]
}

proc ::GX::MathematicsPresentation::validate {value} {
    if {[string bytelength $value]>4096 || [catch {dict size $value} size] || [llength $value]!=2*$size} {
        error {Mathematics layout must be a bounded dictionary with unique fields.}
    }
    set defaults [defaults]
    dict for {key unused} $value {
        if {![dict exists $defaults $key]} {error "Unknown Mathematics layout field: $key"}
    }
    set value [dict merge $defaults $value]
    if {[dict get $value schema] ne {1}} {error {Unsupported Mathematics layout version.}}
    foreach section {tabs panels} {
        set choices [dict get $value $section]
        if {[catch {dict size $choices} size] || [llength $choices]!=2*$size} {
            error "Mathematics layout $section must have unique fields."
        }
        dict for {key enabled} $choices {
            if {![dict exists $defaults $section $key] || ![string is boolean -strict $enabled]} {
                error "Invalid Mathematics layout $section choice: $key"
            }
        }
        set normalized {}
        dict for {key enabled} [dict merge [dict get $defaults $section] $choices] {
            dict set normalized $key [expr {$enabled ? 1 : 0}]
        }
        dict set value $section $normalized
    }
    set visible {}
    dict for {page enabled} [dict get $value tabs] {if {$enabled} {lappend visible $page}}
    if {![llength $visible]} {error {Keep at least one Mathematics tab visible.}}
    if {[dict get $value active] ni $visible} {error {The active Mathematics tab must be visible.}}
    set fraction [dict get $value sash]
    if {![string is double -strict $fraction] ||
        [catch {expr {$fraction>=0.1 && $fraction<=0.9}} finite] || !$finite} {
        error {The Mathematics split preference must be finite and between 0.1 and 0.9.}
    }
    dict set value sash [expr {double($fraction)}]
    return $value
}

proc ::GX::MathematicsPresentation::get {} {
    variable field
    variable notice
    set notice {}
    if {[dict exists $::GX::configurationSaved $field] &&
        [catch {validate [dict get $::GX::configurationSaved $field]} reason]} {
        set notice "Saved Mathematics layout is unavailable: $reason Using the default layout."
    }
    ::GX::configurationRegister $field [dict create group Viewers label {Mathematics layout} \
        type string default [defaults] scope user scopes {user} visible 0 \
        application on_reopen validator ::GX::MathematicsPresentation::validate]
    return [validate [::GX::configurationGet $field]]
}

proc ::GX::MathematicsPresentation::commit {value} {
    variable field
    variable notice
    set before [get]
    set value [validate $value]
    if {$value eq $before && [dict exists $::GX::configurationSaved $field] &&
        [dict get $::GX::configurationSaved $field] eq $value} {return $value}
    ::GX::configurationSet $field $value
    if {[catch {::GX::configurationSave [list $field] 0} message options]} {
        ::GX::configurationSet $field $before
        set notice "The Mathematics layout was not saved: $message"
        return -options $options $message
    }
    set notice {}
    return $value
}

# Stored with native Workspace properties. The model and calculation History
# retain their original owners and never depend on the layout.
proc ::GX::MathematicsPresentation::typedLayout {value} {
    return [::GX::nativeWorkspaceEncode {record {schema int tabs {map bool} panels {map bool} active text sash real}} [validate $value]]
}

proc ::GX::MathematicsPresentation::workspaceLayout {w receipt} {
    variable views
    variable notice
    set fallback [get]
    set views($w,notice) $notice
    set views($w,retain_unknown) 0
    if {![dict exists $receipt typed_properties]} {return $fallback}
    set properties [lindex [dict get $receipt typed_properties] 1]
    if {![dict exists $properties mathematics.presentation]} {return $fallback}
    set wire [dict get $properties mathematics.presentation]
    if {[catch {
        set value [validate [::GX::nativeWorkspaceDecode $wire]]
        if {![::GX::workspaceNative typed_equivalent $wire [typedLayout $value]]} {
            error {The stored layout has incompatible field types.}
        }
    } reason]} {
        set views($w,retain_unknown) 1
        set views($w,notice) "The saved Workspace layout could not be applied. User defaults are shown. $reason"
        return $fallback
    }
    set views($w,notice) {}
    return $value
}

proc ::GX::MathematicsPresentation::withWorkspaceLayout {w properties receipt} {
    variable views
    if {![info exists views($w,value)] || $views($w,retain_unknown)} {return $properties}
    if {$properties eq {}} {
        set properties [expr {$receipt eq {} ? [list object {}] : [::GX::nativeWorkspaceProperties [dict get $receipt id]]}]
    }
    lassign $properties type fields
    if {$type ne {object}} {error {Workspace properties must be an object.}}
    dict set fields mathematics.presentation [typedLayout $views($w,value)]
    return [list object $fields]
}
