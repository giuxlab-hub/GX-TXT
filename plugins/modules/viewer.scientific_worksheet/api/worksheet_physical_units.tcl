# Explicit module-local physical normalization; original cells are never changed.
# SPDX-License-Identifier: GPL-3.0-or-later
proc ::GX::ScientificWorksheet::_physicalUnitOperand {item} {
    set source [dict get $item unit]
    switch -- $source {
        L {set target m^3;set forward {x * 0.001};set inverse {x / 0.001}}
        mg/L {set target g/m^3;set forward x;set inverse x}
        default {return $item}
    }
    set specification [dict create canonical_unit $target to_canonical $forward from_canonical $inverse]
    set value [lindex [::GX::unitRegistryConvertValues $source $target [list [dict get $item value]] $specification] 0]
    set records [_sourceLineage $item]
    set record [dict create transform "worksheet_physical_unit_normalization v2.1.4; forward=$forward; inverse=$inverse" source_unit $source target_unit $target]
    if {$record ni $records} {lappend records $record}
    dict set item value $value;dict set item unit $target;dict set item source_lineage $records
    return $item
}
