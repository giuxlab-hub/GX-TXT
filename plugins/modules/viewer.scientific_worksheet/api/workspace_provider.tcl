# SPDX-License-Identifier: GPL-3.0-or-later
# Metadata discovery does not load GUI/rendering/scientific runtimes.
namespace eval ::GX::WorksheetWorkspace {}
source [file join [file dirname [info script]] workspace_native.tcl]
proc ::GX::WorksheetWorkspace::validate {payload} {
    ::GX::modulePublicApiActivate viewer.scientific_worksheet SCIENTIFIC_WORKSHEET_API_v1
    if {[dict exists $payload presentation navigation_extent]} {
        set extent [dict get $payload presentation navigation_extent]
        foreach {axis limit} {rows 1000000 columns 702} {
            if {![dict exists $extent $axis]} {error "Worksheet navigation extent requires $axis"}
            set count [dict get $extent $axis]
            if {![string is entier -strict $count] || $count < 1 || $count > $limit} {
                error "Worksheet navigation extent $axis must be an integer from 1 to $limit"
            }
        }
    }
    return [::GX::ScientificWorksheet::workspaceValidate $payload]
}
proc ::GX::WorksheetWorkspace::open {id} {
    ::GX::modulePublicApiActivate viewer.scientific_worksheet SCIENTIFIC_WORKSHEET_API_v1
    return [::GX::ScientificWorksheet::workspaceOpen $id]
}
