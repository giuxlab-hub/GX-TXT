# SPDX-License-Identifier: GPL-3.0-or-later
# Scientific extension of the existing Object Origin representation/authority.
proc ::GX::documentOriginRead {document} {
    return [datasetPublicationV2DictDefault [interactiveDocumentRead $document] origin [_originUnknown]]
}
proc ::GX::datasetOriginRead {dataset {session {}}} {
    set session [_sessionInspectionRequire $session]
    return [datasetPublicationV2DictDefault [datasetMetadataRead $session $dataset] origin.definition [_originUnknown]]
}
proc ::GX::resourceOriginRead {resource} {
    interactiveDocumentResourceInfo $resource
    return [datasetPublicationV2DictDefault [dict get $resource metadata] origin [_originUnknown]]
}
proc ::GX::_scientificResourceOrigin {document kind} {
    # Reuse the existing integrity-checked Document snapshot owner. Derive both
    # provenance fields from one validated receipt rather than rereading it.
    set owner [interactiveDocumentReadCached $document stored 0]
    return [_originCreate $kind [dict create document_id $document revision [dict get $owner revision] origin_snapshot [datasetPublicationV2DictDefault $owner origin [_originUnknown]]]]
}
proc ::GX::_scientificImportedOrigin {} {
    set origin [_originUnknown]
    dict lappend origin events [dict create kind receive_resource installation_id [installationIdentityCurrent] at [projectTimestamp]]
    return $origin
}
proc ::GX::_scientificPublicationMetadata {session dataset metadata sources {preserveExisting 1} {groupOriginVariable {}}} {
    # Replacement does not rewrite an existing Dataset's original creator.
    if {$preserveExisting && [datasetField $dataset id {}] ne {}} {
        dict set metadata origin.definition [datasetOriginRead $dataset $session]
    } elseif {![dict exists $metadata origin.definition]} {
        set parents {};foreach id $sources {dict set parents $id [datasetOriginRead $id $session]}
        set parent [dict create source_dataset_origins $parents source_origin [_originUnknown]]
        if {$groupOriginVariable eq {}} {
            dict set parent session_origin [sessionOriginRead $session]
            set origin [_originCreate dataset_publication $parent]
        } else {
            upvar 1 $groupOriginVariable snapshot
            # One atomic group publishes under one installation and Session
            # origin. Each record still keeps its own creation timestamp.
            if {$snapshot eq {}} {
                set snapshot [list [sessionOriginRead $session] [_originCreate dataset_publication]]
            }
            lassign $snapshot sessionOrigin origin
            dict set parent session_origin $sessionOrigin
            dict set origin parent $parent
            dict set origin created_at [projectTimestamp]
        }
        dict set metadata origin.definition $origin
    }
    return $metadata
}
