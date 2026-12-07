# SPDX-License-Identifier: GPL-3.0-or-later
# Original Dataset registries/transactions own complete binary objects. Only
# trusted installed code can register the content admission command.
namespace eval ::GX::DatasetBinaryObject {
    variable writers {}
    variable readers {}
    variable serial 0
}
proc ::GX::datasetBinaryObjectProviderRegister {provider storage admissionCommand maxBytes} {
    variable datasetWriterProviderCommand
    variable datasetStorageProviderCommand
    set provider [string tolower [string trim $provider]]
    if {[info exists datasetWriterProviderCommand($provider)] || [info exists datasetStorageProviderCommand($provider)]} {error {Binary object provider identity is already registered}}
    if {![string is entier -strict $maxBytes] || $maxBytes<1 || $maxBytes>16777280} {error {Binary object budget must be1..16777280 bytes}}
    if {![llength $admissionCommand] || ![llength [info commands [lindex $admissionCommand 0]]]} {error {Binary object content admission owner is unavailable}}
    set config [dict create storage $storage admission $admissionCommand max_bytes $maxBytes]
    datasetWriterProviderRegister $provider [list ::GX::datasetBinaryObjectWriter $config] [dict create complete_object 1 managed_binary_write 1] 1 $storage
    datasetStorageProviderRegister $provider [list ::GX::datasetBinaryObjectReader $config] [dict create read_object 1]
    return $provider
}
proc ::GX::_datasetPublicationV2ObjectProviderCheck {plan} {
    variable datasetPublicationPlan
    variable datasetWriterProviderCommand
    variable datasetWriterProviderCaps
    variable datasetWriterProviderVersion
    variable datasetWriterProviderObjectFormat
    set provider $datasetPublicationPlan($plan,provider)
    foreach name {datasetWriterProviderCommand datasetWriterProviderCaps datasetWriterProviderVersion datasetWriterProviderObjectFormat} {
        if {![info exists ${name}($provider)]} {error {Binary object provider was removed during publication}}
    }
    set current [list $datasetWriterProviderCommand($provider) $datasetWriterProviderCaps($provider) $datasetWriterProviderVersion($provider) $datasetWriterProviderObjectFormat($provider)]
    if {$current ne $datasetPublicationPlan($plan,object_provider_binding)} {error {Binary object provider changed during publication}}
}
proc ::GX::datasetPublicationV2WriteObject {writer bytes} {
    variable datasetPublicationWriter
    variable datasetPublicationPlan
    datasetPublicationV2RequireWriter $writer
    set plan $datasetPublicationWriter($writer,plan)
    if {$datasetPublicationPlan($plan,object_format) eq {}} {error {The selected writer does not support complete objects}}
    _datasetPublicationV2ObjectProviderCheck $plan
    if {[info exists datasetPublicationWriter($writer,object_written)]} {error {A complete object was already written}}
    datasetPublicationV2ProviderCall $writer write_object $bytes
    set datasetPublicationWriter($writer,object_written) 1
}
proc ::GX::datasetPublicationV2WriteObjectResource {writer values} {
    if {![datasetPublicationV2IsResource $values]} {error {Complete object writes require an owned binary resource}}
    set resource [datasetPublicationV2ValidateResource $values]
    if {[dict get $resource dtype] ne {uint8}} {error {Complete object transport preserves uint8 bytes without numeric conversion}}
    set count [dict get $resource byte_count]
    if {$count<1 || $count>16777280} {error {Complete object transport exceeds its byte budget}}
    set capture [_datasetBinaryObjectCapture [file join [dict get $resource resource_root] [dict get $resource resource_id]] $count]
    datasetPublicationV2WriteObject $writer [dict get $capture bytes]
}
proc ::GX::_datasetBinaryObjectCapture {path limit} {
    documentNativeEnsure
    set before [::GX::NativeDocument::snapshotCache identity $path]
    if {[dict get $before size]<1 || [dict get $before size]>$limit} {error {Binary object source exceeds its installed byte budget}}
    # Mutable transaction staging requires a fresh descriptor read even if
    # the filesystem gives two rapid writes identical timestamps.
    set capture [::GX::NativeDocument::boundedSourceCapture $path $limit]
    if {[dict get $capture identity] ne $before || [string length [dict get $capture bytes]]!=[dict get $before size]} {error {Binary object changed during bounded capture}}
    return $capture
}
proc ::GX::_datasetBinaryObjectReceipt {config phase bytes context previous} {
    set receipt [uplevel #0 [list {*}[dict get $config admission] $phase $bytes $context $previous]]
    if {[string length $receipt]>65536 || [lsort [dict keys $receipt]] ne {authority metadata}} {error {Content owner returned an invalid bounded admission receipt}}
    set metadata [dict get $receipt metadata]
    if {![dict exists $metadata object_schema_id]} {error {Content admission receipt has no object schema identity}}
    dict for {key value} $metadata {
        if {$key ni {object_schema_id source_definition_sha256 source_metadata_sha256 source_view_sha256 source_projection_id}} {error {Content owner returned an unsupported object metadata field}}
        if {$key in {source_definition_sha256 source_metadata_sha256 source_view_sha256}} {
            if {![regexp {^[0-9a-f]{64}$} $value]} {error {Invalid admitted source identity}}
        } elseif {$value eq {} || [string length $value]>256 || [regexp {[\x00-\x20\x7f]} $value]} {error {Invalid admitted object schema or projection identity}}
    }
    if {$phase ne {admit} && $receipt ne $previous} {error {Content admission authority changed during the object operation}}
    return $receipt
}
proc ::GX::datasetBinaryObjectWriter {config operation token args} {
    variable ::GX::DatasetBinaryObject::writers
    variable ::GX::DatasetBinaryObject::serial
    if {$operation eq {open}} {
        if {[dict size $writers]>=8} {error {At most eight binary object writers may be open}}
        set context [lindex $args 0]
        if {[dict get $context contract] ne [dict get $config storage contract]} {error {Binary object contract differs from its installed owner}}
        set token "binary-object-writer#[incr serial]"
        dict set writers $token [dict create context $context status open]
        return $token
    }
    if {$operation in {abort committed}} {dict unset writers $token;return}
    if {![dict exists $writers $token]} {error {Unknown or closed binary object writer}}
    set state [dict get $writers $token]
    set context [dict get $state context]
    set path [dict get $context temp_path]
    switch -- $operation {
        write_object {
            if {[dict get $state status] ne {open}} {error {Binary object is already complete}}
            set bytes [lindex $args 0]
            if {[string length $bytes]<1 || [string length $bytes]>[dict get $config max_bytes]} {error {Binary object exceeds its installed byte budget}}
            # The public resource adapter supplies exact uint8 bytes. Trusted
            # Tcl callers normalize their owned byte buffer here once.
            set bytes [binary format a* $bytes]
            set receipt [_datasetBinaryObjectReceipt $config admit $bytes $context {}]
            # The original Resource/stage owner has already reserved this
            # exact empty file. Preserve that inode and its tracking identity.
            documentNativeEnsure
            set reserved [::GX::NativeDocument::snapshotCache identity $path]
            if {[dict get $reserved size]!=0} {error {Reserved object staging file is not empty}}
            ::GX::NativeDocument::writeReservedSource $path $reserved [binary format a* $bytes] [dict get $config max_bytes]
            set capture [_datasetBinaryObjectCapture $path [dict get $config max_bytes]]
            if {[dict get $capture bytes] ne $bytes} {error {Staged binary object differs from its admitted bytes}}
            dict set state receipt $receipt
            dict set state identity [dict get $capture identity]
            dict set state sha256 [::GX::NativeDocument::snapshotCache digest $bytes]
            dict set state status written
            dict set writers $token $state
            return
        }
        finalize - precommit {
            if {[dict get $state status] ne {written}} {error {Binary object writer has no complete admitted object}}
            set capture [_datasetBinaryObjectCapture $path [dict get $config max_bytes]]
            if {[dict get $capture identity] ne [dict get $state identity] ||
                [::GX::NativeDocument::snapshotCache digest [dict get $capture bytes]] ne [dict get $state sha256]} {error {Staged binary object changed after content admission}}
            _datasetBinaryObjectReceipt $config recheck [dict get $capture bytes] $context [dict get $state receipt]
            # A content owner may wait for a managed Job. Recheck the held
            # staged bytes after that wait before the transaction can place it.
            set current [_datasetBinaryObjectCapture $path [dict get $config max_bytes]]
            if {[dict get $current identity] ne [dict get $capture identity] ||
                [::GX::NativeDocument::snapshotCache digest [dict get $current bytes]] ne [dict get $state sha256]} {error {Staged binary object changed during content authority recheck}}
            return [dict create object_byte_count [dict get $capture identity size] object_metadata [dict get $state receipt metadata]]
        }
        diagnostics {return [dict create complete_objects_written [expr {[dict get $state status] eq {written}}]]}
        flush {return}
        default {error "Unsupported binary object writer operation: $operation"}
    }
}
proc ::GX::datasetBinaryObjectReader {config operation token args} {
    variable ::GX::DatasetBinaryObject::readers
    variable ::GX::DatasetBinaryObject::serial
    if {$operation eq {open}} {
        if {[dict size $readers]>=8} {error {At most eight binary object readers may be open}}
        set context [lindex $args 0]
        set record [dict get $context descriptor record]
        if {[dict get $record contract] ne [dict get $config storage contract]} {error {Dataset contract differs from its installed object owner}}
        foreach field {format media_type} {if {[dict get $record $field] ne [dict get $config storage $field]} {error {Dataset representation differs from its installed object owner}}}
        if {[dict get $record storage_kind] ne {binary}} {error {Object Dataset must retain binary storage}}
        set capture [_datasetBinaryObjectCapture [dict get $context path] [dict get $config max_bytes]]
        if {[::GX::NativeDocument::snapshotCache digest [dict get $capture bytes]] ne [dict get $record sha256]} {error {Binary object differs from its Dataset integrity identity}}
        set receipt [_datasetBinaryObjectReceipt $config admit [dict get $capture bytes] $context {}]
        dict for {field value} [dict get $receipt metadata] {if {![dict exists $record $field] || [dict get $record $field] ne $value} {error {Dataset source metadata differs from admitted object bytes}}}
        set token "binary-object-reader#[incr serial]"
        dict set readers $token [dict create context $context identity [dict get $capture identity] receipt $receipt config $config]
        return $token
    }
    if {$operation eq {close}} {dict unset readers $token;return}
    if {![dict exists $readers $token]} {error {Unknown or closed binary object reader}}
    set state [dict get $readers $token]
    if {[dict get $state config] ne $config} {error {Binary object reader provider changed after admission}}
    switch -- $operation {
        read_object {
            set context [dict get $state context]
            set capture [_datasetBinaryObjectCapture [dict get $context path] [dict get $config max_bytes]]
            if {[dict get $capture identity] ne [dict get $state identity] ||
                [::GX::NativeDocument::snapshotCache digest [dict get $capture bytes]] ne [dict get $context descriptor record sha256]} {error {Binary object changed after reader admission}}
            _datasetBinaryObjectReceipt $config recheck [dict get $capture bytes] $context [dict get $state receipt]
            return [dict get $capture bytes]
        }
        metadata {return [dict create variables {} row_count -1 object_metadata [dict get $state receipt metadata]]}
        diagnostics {return [dict create complete_object 1]}
        default {error "Unsupported binary object reader operation: $operation"}
    }
}
