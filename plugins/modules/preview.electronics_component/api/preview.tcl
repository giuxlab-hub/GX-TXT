# SPDX-License-Identifier: GPL-3.0-only
namespace eval ::GX::ElectronicsPreview {
    variable root [file dirname [file dirname [info script]]]
    variable mounts {}
    variable hosts {}
    variable serial 0
}

proc ::GX::ElectronicsPreview::get {dict key {default {}}} {
    if {[dict exists $dict $key]} {return [dict get $dict $key]}
    return $default
}

proc ::GX::ElectronicsPreview::preview {context} {
    set label {Electronic Component}
    set id [get $context dataset_id]
    if {$id ne {} && [::GX::datasetField $id contract {}] eq {electronics.heatsink}} {
        set label {Heatsink}
    }
    return [dict create tabs [list [dict create id component label $label kind gui]]]
}

proc ::GX::ElectronicsPreview::readEntry {path digest} {
    set capture [::GX::_datasetBinaryObjectCapture $path 16777216]
    set bytes [dict get $capture bytes]
    if {[::GX::NativeDocument::snapshotCache digest $bytes] ne $digest} {error {Component record changed during capture}}
    set typed [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 $bytes]]
    return [dict create entry [::GX::nativeWorkspaceDecode $typed] typed $typed]
}

proc ::GX::ElectronicsPreview::guiMount {host context} {
    variable root
    variable hosts
    set id [dict get $context dataset_id]
    set data [::GX::sessionInspectionDatasetPayload $id]
    set record [readEntry [dict get $data path] [dict get $data sha256]]
    set design [::GX::viewerGuiDesignRead [file join $root source design.gxtxt-viewer]]
    ::GX::viewerGuiDesignPreviewMount $design $host ::GX::ElectronicsPreview::action
    ::GX::datasetPreviewGuiControlSet $host component_header "[dict get $record entry label] · $id"
    set panel [::GX::datasetPreviewGuiControlConfigure $host component_content {}]
    dict set hosts $host $panel
    populate $panel $record $id [dict get $data sha256]
    return {}
}

proc ::GX::ElectronicsPreview::action {args} {}
proc ::GX::ElectronicsPreview::guiDispose {host context reason} {
    variable hosts
    if {[dict exists $hosts $host]} {
        set panel [dict get $hosts $host]
        dict unset hosts $host
        dispose $panel $panel
    }
}
proc ::GX::ElectronicsPreview::openLibrary {parent reference {inspection {}}} {
    variable serial
    if {$inspection eq {}} {
        set parameters [format {{"reference":%s,"component_recipe":true,"include_relations":false}} \
            [::GX::LibraryEntryAcquisitionDispatchAPIv1::_strings $reference]]
        set inspection [::GX::ScientificLibraryManagerAPIv1::domainRequest inspect_record $parameters]
    }
    set detail [dict get $inspection entry]
    set record [dict create entry $detail reference $reference recipe [get $detail component_recipe_json]]
    set w .component_inspection[incr serial]
    toplevel $w
    wm transient $w [winfo toplevel $parent]
    set kind [expr {[get [dict get $record entry fields] component_kind] eq {heatsink} ? {Heatsink} : {Electronic Component}}]
    wm title $w "[dict get $record entry label] · $kind"
    wm geometry $w 1050x690
    populate $w $record "[dict get $reference library_id]/[dict get $reference entry_id]" [dict get $detail content_sha256]
    bind $w <Escape> [list destroy $w]
    return $w
}

proc ::GX::ElectronicsPreview::rows {parent columns rows empty} {
    if {![llength $rows]} {
        ttk::label $parent.empty -text $empty -padding 12 -wraplength 650
        pack $parent.empty -anchor nw
        return {}
    }
    ::GX::LibraryBrowser::table $parent.values $columns
    pack $parent.values -fill both -expand 1 -padx 6 -pady 6
    set tree $parent.values.tree
    set index 0
    foreach row $rows {$tree insert {} end -id [incr index] -values $row}
    return $tree
}

proc ::GX::ElectronicsPreview::resourceName {resource} {
    return [get $resource original_filename [get $resource title [get $resource role {Resource}]]]
}

proc ::GX::ElectronicsPreview::populate {panel record identity digest} {
    variable mounts
    set entry [dict get $record entry]
    set fields [dict get $entry fields]
    set origin [dict get $entry provenance]
    set model [get $fields package_model]
    set sink [get $fields heatsink]
    set resources {}
    foreach asset [get $entry component_resources] {
        set data [dict get $asset resource]
        if {[dict exists $asset inline_index]} {
            set data [lindex [dict get $entry resources] [dict get $asset inline_index]]
        }
        lappend resources [dict merge [dict remove $asset resource] [dict create data $data]]
    }
    set attachmentIndex 0
    foreach asset [expr {[dict exists $entry component_resources] ? {} : [get $entry resources]}] {
        set row [dict create data $asset]
        if {[dict exists $record reference]} {dict set row reference [dict get $record reference];dict set row index $attachmentIndex}
        incr attachmentIndex
        lappend resources $row
    }
    foreach relation [expr {[dict exists $entry component_resources] ? {} : [get $entry relations]}] {
        if {[get $relation relation_type] ni {electronics.has_document electronics.has_media}} continue
        set target [dict get $relation target]
        if {[get $target kind] ne {library_entry}} {
            set url [get $target external_id]
            if {[string match https://* $url]} {
                set role [expr {[get $relation relation_type] eq {electronics.has_document} ? {document} : {linked_media}}]
                lappend resources [dict create data [dict create role $role url $url availability external source_id [get $relation source_id]]]
            }
            continue
        }
        # Asset bytes are staged only when the user requests the original.
        if {[catch {::GX::ScientificLibraryManagerAPIv1::domainRequest detail \
            [format {{"reference":%s}} [::GX::LibraryEntryAcquisitionDispatchAPIv1::_strings $target]]} related]} continue
        set i 0
        foreach asset [get $related resources] {
            lappend resources [dict create data $asset reference $target index $i]
            incr i
        }
    }
    dict set mounts $panel [dict create entry $entry record $record resources $resources identity $identity digest $digest viewport {} allocation {} photos {}]
    bind $panel <Destroy> +[list ::GX::ElectronicsPreview::dispose $panel %W]

    ttk::notebook $panel.tabs
    set n $panel.tabs
    pack $n -fill both -expand 1
    set tabs {overview Overview properties Properties docs Datasheets terminals Terminals package Package
        footprint Footprint model {3D Model} simulation {Simulation Models} sources Sources}
    if {$sink ne {}} {set tabs {overview Overview thermal Thermal mounting Mounting model {3D Model}
        docs Datasheets properties Properties sources Sources}}
    foreach {id label} $tabs {
        ttk::frame $n.$id
        $n add $n.$id -text $label
    }
    set overview [list [list Name [dict get $entry label]]]
    foreach {key label} {manufacturer Manufacturer mpn MPN lcsc_part_number LCSC mouser_part_number Mouser category Category
        subcategory Subcategory variant Package description Description} {
        if {[get $fields $key] ne {}} {lappend overview [list $label [get $fields $key]]}
    }
    set documents {};set docindices {};set photos {};set photoindices {};set srcrows {};set simrows {}
    set index -1
    foreach record $resources {
        incr index
        set asset [dict get $record data]
        set role [get $asset role];set type [get $asset media_type]
        set name [resourceName $asset];set status [get $asset snapshot_status [get $asset availability]]
        set attribution [get $asset source_id [get $origin source_id]]
        set url [get $asset url]
        lappend srcrows [list $name $role $attribution [get $asset retrieved_at] $status $url [get $asset diagnostic]]
        if {$role in {datasheet document compliance document_text footprint_file} || $type eq {application/pdf}} {
            lappend documents [list $name $role [get $asset revision] $attribution $status $url]
            lappend docindices $index
        }
        if {$role eq {photo} || [string match image/* $type]} {
            if {[get $asset primary 0]} {
                set photos [linsert $photos 0 $name];set photoindices [linsert $photoindices 0 $index]
            } else {lappend photos $name;lappend photoindices $index}
        }
        if {$role eq {spice_model}} {lappend simrows [list $name SPICE [get $asset role] {} {} {} $attribution]}
    }
    set step [stepIndex $panel]
    if {$step>=0} {set modelLabel {Imported STEP model}} elseif {$model ne {}} {set modelLabel {Nominal parametric package}} else {set modelLabel Unavailable}
    lappend overview [list Images [llength $photos]] [list Datasheets [llength $documents]] \
        [list {Footprint pads} [llength [get $fields footprint]]] [list {3D Model} $modelLabel]
    if {$sink ne {}} {
        set material [lmap row [dict get $sink materials] {dict get $row material}]
        set fan [dict get $sink fan]
        set fanLabel [dict get {none Passive integrated {Integrated fan} associated {Associated fan} unknown Unknown} [dict get $fan status]]
        if {[dict exists $fan included] && [dict get $fan status] eq {associated}} {
            append fanLabel [expr {[dict get $fan included] ? { (included)} : { (optional)}}]
        }
        set ratings [dict get $sink thermal resistance]
        set dimensions [dict get $sink dimensions_mm]
        lappend overview [list Materials [join [lsort -unique $material] {, }]] \
            [list Finish [get [get $sink finish] description {Unspecified}]] \
            [list Envelope "[join [lmap axis {length width height} {dict get $dimensions $axis}] { × }] mm"] \
            [list Cooling $fanLabel] [list {Thermal resistance} [expr {[llength $ratings] ?
                "[llength $ratings] ratings · see Thermal" : {Uncharacterized}}]]
        heatsinkDetails $n $sink
        foreach rating $ratings {
            set source [dict get $rating source]
            lappend srcrows [list "[string totitle [dict get $rating convection]] thermal resistance" Rating \
                [heatsinkSource $source] {} {} $source [dict get $rating conditions]]
        }
        foreach {domain propertyRows} [list Thermal [get [dict get $sink thermal] properties] Fan [get $fan properties]] {
            foreach row $propertyRows {
                set source [dict get $row source]
                lappend srcrows [list [dict get $row name] $domain [heatsinkSource $source] {} {} $source {}]
            }
        }
        foreach row [dict get $sink materials] {
            set source [dict get $row source]
            lappend srcrows [list [dict get $row region] Material [heatsinkSource $source] {} {} $source [dict get $row material]]
        }
    }
    if {[llength $photos]} {
        ttk::frame $n.overview.photos
        ttk::combobox $n.overview.photos.selection -state readonly -width 42 -values $photos
        $n.overview.photos.selection current 0
        ttk::button $n.overview.photos.open -text {View image} -command [list ::GX::ElectronicsPreview::photo $panel $photoindices]
        pack $n.overview.photos.selection $n.overview.photos.open -side left -padx 4
        ttk::label $n.overview.photos.thumb
        pack $n.overview.photos.thumb -side left -padx 5
        pack $n.overview.photos -side top -anchor w -padx 6 -pady 5
        bind $n.overview.photos.selection <<ComboboxSelected>> [list ::GX::ElectronicsPreview::thumbnail $panel $photoindices]
        after idle [list ::GX::ElectronicsPreview::thumbnail $panel $photoindices]
    }
    rows $n.overview {Information Value} $overview {No identification details.}
    set claims {}
    foreach item [get $fields properties] {
        set source [get $item source_id [get $origin source_id]]
        set value [get $item value [get $item source_value]]
        lappend claims [list [get $item category {General}] [get $item source_name] $value [get $item unit] [get $item minimum] \
            [get $item maximum] [get $item tolerance] [get $item conditions_text] $source [get $item source_value]]
        lappend srcrows [list [get $item source_name] Property $source [get $origin retrieved_at] [get $item origin] [get $item source_url] [get $item notes]]
    }
    rows $n.properties {Category Property Value Unit Minimum Maximum Tolerance Conditions Source {Original value}} \
        [lsort -dictionary -index 0 $claims] {No technical properties are available.}
    set docs [rows $n.docs {Document Type Revision Source Availability URL} $documents {No datasheets or technical documents are available.}]
    if {$docs ne {}} {
        ttk::button $n.docs.open -text {Open selected document} -command [list ::GX::ElectronicsPreview::selectedResource $panel $docs $docindices]
        pack $n.docs.open -anchor w -padx 6 -pady 4
    }
    if {$sink eq {}} {
    set terminalRows {};set existing {}
    foreach pin [get $fields terminals] {
        lappend existing [get $pin number]
        lappend terminalRows [list [get $pin number] [get $pin name] [get $pin function] [get $pin type] \
            [get $pin footprint_pad] [get $pin simulation_terminal] [get $pin x_mm] [get $pin y_mm] Declared]
    }
    if {$step<0} {
        foreach pin [get $model terminals] {
            if {[get $pin number] in $existing} continue
            lassign [get $pin position_mm] x y
            lappend terminalRows [list [get $pin number] {} {} {} {} {} $x $y {Nominal package}]
        }
    }
    rows $n.terminals {Pin Name Function Type {Footprint pad} {Simulation terminal} {X (mm)} {Y (mm)} Origin} \
        $terminalRows {No terminals are characterized.}
    set packageRows {}
    foreach {key label} {name {Package name} definition Definition family Family source_url Source coordinate_system Coordinates representation Approximation terminal_count {Terminal count}} {
        if {[get $model $key] ne {}} {lappend packageRows [list $label [get $model $key] {}]}
    }
    set library [get $model package_library]
    if {$library ne {}} {
        lappend packageRows [list {3D package library} [get $library name] {}]
        lappend packageRows [list {Library version} [get $library version] {}]
    }
    dict for {key value} [get $model parameters_mm] {lappend packageRows [list [string map {_ { }} $key] $value mm]}
    rows $n.package {Property Value Unit} $packageRows {No dimensional package definition is available.}
    footprint $n.footprint [get $fields footprint]
    } elseif {$step < 0 && $model ne {}} {
        set modelLabel {Nominal heatsink · native 3D model}
    }
    ttk::label $n.model.origin -text $modelLabel -padding 6
    pack $n.model.origin -anchor w
    ttk::frame $n.model.view
    pack $n.model.view -fill both -expand 1
    bind $n <<NotebookTabChanged>> [list ::GX::ElectronicsPreview::tab $panel]
    if {$sink eq {}} {
    foreach item [get $fields simulation_models] {
        lappend simrows [lmap key {name format type simulator parameters terminals source} {get $item $key}]
    }
    set simulation [rows $n.simulation {Name Format Type Simulator Parameters Terminals Provenance} $simrows {No simulation models are available.}]
    if {$simulation ne {}} {
        set indexes {}
        for {set i 0} {$i<[llength $resources]} {incr i} {
            if {[get [dict get [lindex $resources $i] data] role] eq {spice_model}} {lappend indexes $i}
        }
        if {[llength $indexes]} {
            ttk::button $n.simulation.open -text {Open original model} -command [list ::GX::ElectronicsPreview::selectedResource $panel $simulation $indexes]
            pack $n.simulation.open -anchor w -padx 6 -pady 3
        }
    }
    }
    set sources [linsert $srcrows 0 [list [dict get $entry label] Component [get $origin source_id] \
        [get $origin retrieved_at] {} [get $origin source_url] [get $origin method]]]
    rows $n.sources {Item Role Source {Acquired at} Availability URL Details} $sources {No source information.}
}

proc ::GX::ElectronicsPreview::heatsinkSource {source} {
    if {[regexp {^https?://([^/]+)/} $source -> host]} {return $host}
    return $source
}

proc ::GX::ElectronicsPreview::heatsinkDetails {n sink} {
    set ratings [lmap row [dict get $sink thermal resistance] {
        list [dict get $row path] "[format %.6g [dict get $row value]] K/W" \
            [string totitle [dict get $row convection]] [dict get $row conditions] [heatsinkSource [dict get $row source]]
    }]
    ttk::label $n.thermal.title -text {Thermal resistance} -padding 6
    pack $n.thermal.title -anchor w
    ttk::frame $n.thermal.ratings
    pack $n.thermal.ratings -fill x
    set table [rows $n.thermal.ratings {Path Resistance Convection Conditions Source} $ratings \
        {No thermal resistance is characterized.}]
    if {$table ne {}} {$table configure -height [expr {min(5,[llength $ratings])}]}
    set fan [dict get $sink fan]
    set properties [lmap row [get [dict get $sink thermal] properties] {
        list Body [dict get $row name] [dict get $row value] [get $row unit] [heatsinkSource [dict get $row source]]
    }]
    foreach row [get $fan properties] {
        lappend properties [list Fan [dict get $row name] [dict get $row value] [get $row unit] [heatsinkSource [dict get $row source]]]
    }
    foreach row [dict get $sink materials] {
        lappend properties [list Material [dict get $row region] [dict get $row material] {} [heatsinkSource [dict get $row source]]]
    }
    ttk::label $n.thermal.detail -text {Body, material and fan properties} -padding 6
    pack $n.thermal.detail -anchor w
    ttk::frame $n.thermal.details
    pack $n.thermal.details -fill both -expand 1
    rows $n.thermal.details {Region Property Value Unit Source} $properties {No further thermal properties are characterized.}

    set mounting [dict get $sink mounting]
    ttk::label $n.mounting.head -text "[dict get $mounting style] · [join [dict get $mounting compatibility] {, }]" -padding 6 -wraplength 580
    pack $n.mounting.head -anchor w
    set surfaces [lmap row [dict get $mounting surfaces] {
        list [dict get $row id] [dict get $row kind] [join [dict get $row position_mm] {, }] \
            [join [dict get $row normal] {, }] [join [dict get $row size_mm] { × }]
    }]
    ttk::frame $n.mounting.surfaces
    pack $n.mounting.surfaces -fill both -expand 1
    rows $n.mounting.surfaces {Surface Function {Position (mm)} Normal {Size (mm)}} $surfaces {No mounting surfaces.}
    set fixings [lmap row [dict get $mounting fixing_points] {
        list [dict get $row id] [dict get $row kind] [join [dict get $row position_mm] {, }] \
            [join [dict get $row axis] {, }] [get $row diameter_mm] [get $row notes]
    }]
    ttk::frame $n.mounting.fixings
    pack $n.mounting.fixings -fill both -expand 1
    rows $n.mounting.fixings {Fixing Type {Position (mm)} Axis {Diameter (mm)} Notes} $fixings {No discrete fixing points are specified.}
}

proc ::GX::ElectronicsPreview::footprint {parent pads} {
    if {![llength $pads]} {rows $parent {} {} {No footprint geometry is available.};return}
    set canvas [canvas $parent.drawing -height 220 -background #19232d -highlightthickness 0]
    pack $canvas -fill x -padx 6 -pady 6
    bind $canvas <Map> [list ::GX::ElectronicsPreview::footprintMapped $canvas $pads]
    bind $canvas <Configure> [list ::GX::ElectronicsPreview::drawFootprint $canvas $pads %w %h]
    set data {}
    foreach pad $pads {lappend data [lmap key {number x_mm y_mm width_mm height_mm drill_mm shape rotation_deg} {get $pad $key}]}
    rows $parent {Pad {X (mm)} {Y (mm)} {Width (mm)} {Height (mm)} {Drill (mm)} Shape Rotation} $data {}
}

proc ::GX::ElectronicsPreview::footprintMapped {canvas pads} {
    after idle [list ::GX::ElectronicsPreview::footprintRefresh $canvas $pads]
}
proc ::GX::ElectronicsPreview::footprintRefresh {canvas pads} {
    if {[winfo exists $canvas] && [winfo ismapped $canvas]} {
        drawFootprint $canvas $pads [winfo width $canvas] [winfo height $canvas]
    }
}
proc ::GX::ElectronicsPreview::drawFootprint {c pads width height} {
    $c delete all
    set extent .1
    foreach pad $pads {
        foreach {axis size} {x_mm width_mm y_mm height_mm} {
            if {[string is double -strict [get $pad $axis]] && [string is double -strict [get $pad $size]]} {
                set extent [expr {max($extent,abs([get $pad $axis])+[get $pad $size]/2.)}]
            }
        }
    }
    set scale [expr {max(1,min($width,$height)-38)/(2*$extent)}]
    foreach p $pads {
        set values [lmap key {x_mm y_mm width_mm height_mm} {get $p $key}]
        if {[llength [lsearch -all -exact $values {}]]} continue
        lassign $values x y w h
        set a [expr {$width/2.+$x*$scale}];set b [expr {$height/2.-$y*$scale}]
        set bounds [list [expr {$a-$w*$scale/2}] [expr {$b-$h*$scale/2}] [expr {$a+$w*$scale/2}] [expr {$b+$h*$scale/2}]]
        set shape [expr {[get $p shape] in {circle oval} ? {oval} : {rectangle}}]
        set rotation [get $p rotation_deg 0]
        if {$shape eq {rectangle} && $rotation && [string is double -strict $rotation]} {
            set angle [expr {$rotation*acos(-1)/180.}]
            set corners {}
            foreach {sx sy} {-1 -1 1 -1 1 1 -1 1} {
                set u [expr {$sx*$w/2.}];set v [expr {$sy*$h/2.}]
                lappend corners [expr {$a+$scale*($u*cos($angle)-$v*sin($angle))}] [expr {$b-$scale*($u*sin($angle)+$v*cos($angle))}]
            }
            $c create polygon {*}$corners -fill #f3cb71 -outline #f8eabf
        } else {$c create $shape {*}$bounds -fill #f3cb71 -outline #f8eabf}
        set d [get $p drill_mm]
        if {[string is double -strict $d] && $d>0} {
            set r [expr {$d*$scale/2.}]
            $c create oval [expr {$a-$r}] [expr {$b-$r}] [expr {$a+$r}] [expr {$b+$r}] -fill #19232d -outline #f8eabf
        }
        $c create text $a [expr {$b-8-$h*$scale/2.}] -text [get $p number] -fill white
    }
    $c create line 15 [expr {$height-16}] [expr {15+$scale}] [expr {$height-16}] -fill white
    $c create text 15 [expr {$height-25}] -anchor w -text {1 mm} -fill white
}

proc ::GX::ElectronicsPreview::stepIndex {panel} {
    variable mounts
    set index -1
    foreach item [dict get $mounts $panel resources] {
        incr index
        set asset [dict get $item data]
        if {[get $asset media_type] eq {model/step} && [get $asset availability] eq {local}} {return $index}
    }
    return -1
}

proc ::GX::ElectronicsPreview::release {allocation} {
    set id [dict get $allocation id]
    catch {::GX::resourceManagementRelease $id}
    catch {::GX::resourceManagementCleanup [list $id]}
}

proc ::GX::ElectronicsPreview::stage {panel index allocation} {
    variable mounts
    set item [lindex [dict get $mounts $panel resources] $index]
    set resource [dict get $item data]
    if {[get $resource availability] ne {local}} {error "Local bytes unavailable. Original URL: [get $resource url]"}
    if {![dict exists $resource data_base64] && [dict exists $item reference]} {
        return [dict get [::GX::LibraryEntryAcquisitionDispatchAPIv1::_stage \
            [dict create reference [dict get $item reference] resource_index [dict get $item index]] $allocation] source_path]
    }
    set bytes [binary decode base64 -strict [dict get $resource data_base64]]
    if {[::GX::NativeDocument::snapshotCache digest $bytes] ne [get $resource sha256]} {error {Component resource digest differs}}
    set path [file join [dict get $allocation path] [file tail [resourceName $resource]]]
    set f [open $path wb]
    try {puts -nonewline $f $bytes} finally {close $f}
    return $path
}

proc ::GX::ElectronicsPreview::thumbnail {panel indices} {
    variable mounts
    if {![winfo exists $panel] || ![dict exists $mounts $panel]} return
    set selected [$panel.tabs.overview.photos.selection current]
    if {$selected<0} return
    set index [lindex $indices $selected]
    set item [lindex [dict get $mounts $panel resources] $index]
    if {[get [dict get $item data] availability] ne {local}} return
    set allocation [::GX::resourceManagementAllocate scientific_library [dict create kind directory lifetime operation retention_seconds 0]]
    if {![catch {
        set p [stage $panel $index $allocation]
        set f [open $p rb];try {set bytes [read $f [expr {1+[::GX::previewSetting image_max_source_bytes]}]]} finally {close $f}
        dict set mounts $panel thumbnail_index $index
        ::GX::datasetPreviewImageMemory $bytes [list ::GX::ElectronicsPreview::thumbReady $panel $index]
    }]} {}
    release $allocation
}

proc ::GX::ElectronicsPreview::thumbReady {panel index response} {
    variable mounts
    if {![winfo exists $panel] || ![dict exists $mounts $panel thumbnail_index] ||
        [dict get $mounts $panel thumbnail_index]!=$index || ![get $response ok]} return
    set original [image create photo -data [binary decode base64 [dict get $response result data_base64]]]
    set size [expr {max([image width $original],[image height $original])}]
    set factor [expr {max(1,int(ceil($size/145.0)))}]
    set thumb [image create photo]
    $thumb copy $original -subsample $factor $factor
    image delete $original
    set label $panel.tabs.overview.photos.thumb
    if {[dict exists $mounts $panel thumbnail]} {image delete [dict get $mounts $panel thumbnail]}
    dict set mounts $panel thumbnail $thumb
    $label configure -image $thumb
}

proc ::GX::ElectronicsPreview::photo {panel indices} {
    set index [$panel.tabs.overview.photos.selection current]
    if {$index>=0} {openResource $panel [lindex $indices $index]}
}

proc ::GX::ElectronicsPreview::selectedResource {panel tree indices} {
    set item [lindex [$tree selection] 0]
    if {$item eq {}} return
    set index [lindex $indices [expr {$item-1}]]
    if {$index ne {}} {openResource $panel $index}
}

proc ::GX::ElectronicsPreview::openResource {panel index} {
    variable mounts
    variable serial
    set asset [dict get [lindex [dict get $mounts $panel resources] $index] data]
    set allocation [::GX::resourceManagementAllocate scientific_library [dict create kind directory lifetime viewer retention_seconds 0]]
    if {[catch {stage $panel $index $allocation} path]} {
        release $allocation
        tk_messageBox -parent [winfo toplevel $panel] -message $path -title {Electronic Component}
        return
    }
    set w .component_resource[incr serial]
    toplevel $w
    wm title $w [resourceName $asset]
    wm geometry $w 760x620
    ttk::button $w.close -text Close -command [list destroy $w]
    pack $w.close -side bottom -anchor e -padx 6 -pady 6
    set type [get $asset media_type]
    if {$type eq {application/pdf}} {
        frame $w.pdf -container 1
        pack $w.pdf -fill both -expand 1
        update idletasks
        set sha [::GX::sha256File $path]
        set receipt [dict create allocation_id [dict get $allocation id] path $path sha256 $sha source_identity \
            [dict create api_id SCIENTIFIC_LIBRARY_MANAGER_API_v1 reference [dict get $mounts $panel identity] sha256 $sha]]
        if {[catch {::GX::datasetMediaViewerOpenArtifact $receipt $w.pdf [resourceName $asset]} owner]} {
            release $allocation
            ttk::label $w.info -text $owner -wraplength 600
            pack $w.info
        } else {
            bind $w <Destroy> [list ::GX::ElectronicsPreview::closePDF $w $owner $allocation %W]
        }
    } elseif {[string match image/* $type]} {
        if {[catch {image create photo -file $path} photo]} {
            set f [open $path rb];try {set bytes [read $f]} finally {close $f}
            ::GX::datasetPreviewImageMemory $bytes [list ::GX::ElectronicsPreview::imageReady $w]
        } else {
            ::GX::LibraryBrowser::imageDisplay $w $photo
        }
        release $allocation
    } else {
        set f [open $path r];try {set contents [read $f 1048576]} finally {close $f}
        release $allocation
        ::GX::sourceSurfaceCreate $w.original [dict create mode read_only language plaintext notice [resourceName $asset]]
        ::GX::sourceSurfaceSet $w.original $contents
        pack $w.original -fill both -expand 1
    }
}

proc ::GX::ElectronicsPreview::imageReady {w response} {
    if {![winfo exists $w]} return
    if {[get $response ok] && [dict exists $response result data_base64]} {
        set photo [image create photo -data [binary decode base64 [dict get $response result data_base64]]]
        ::GX::LibraryBrowser::imageDisplay $w $photo
    } else {ttk::label $w.error -text {The image cannot be displayed.};pack $w.error}
}

proc ::GX::ElectronicsPreview::closePDF {window owner allocation actual} {
    if {$window eq $actual} {catch {::GX::datasetViewerClose $owner [list ::GX::ElectronicsPreview::release $allocation]}}
}

proc ::GX::ElectronicsPreview::tab {panel} {
    variable mounts
    if {![dict exists $mounts $panel]} return
    if {[$panel.tabs select] eq "$panel.tabs.footprint" && [winfo exists $panel.tabs.footprint.drawing]} {
        set pads [get [dict get $mounts $panel entry fields] footprint]
        footprintMapped $panel.tabs.footprint.drawing $pads
    }
    if {[$panel.tabs select] ne "$panel.tabs.model"} return
    set view $panel.tabs.model.view
    if {[winfo children $view] ne {}} return
    if {[stepIndex $panel]<0 && [get [dict get $mounts $panel entry fields] package_model] eq {}} {
        set reason [get [dict get $mounts $panel entry] component_package_diagnostic {No STEP model or compatible package definition is available.}]
        ttk::label $view.empty -text $reason -padding 10
        pack $view.empty -anchor nw
        return
    }
    ttk::button $view.open -text {Load interactive model} -command [list ::GX::ElectronicsPreview::model $panel]
    pack $view.open -anchor nw -padx 8 -pady 4
}

proc ::GX::ElectronicsPreview::model {panel} {
    variable mounts
    set view $panel.tabs.model.view
    $view.open state disabled
    set allocation [::GX::resourceManagementAllocate scientific_library [dict create kind directory lifetime viewer retention_seconds 0]]
    set handle {}
    if {[catch {
        set out [file join [dict get $allocation path] preview.vtp]
        set format vtp
        set step [stepIndex $panel]
        set layer {}
        if {$step>=0} {
            set out [stage $panel $step $allocation]
            set format step
        } else {
            set record [dict get $mounts $panel record]
            set recipe [get $record recipe]
            if {[dict exists $record typed]} {
                set typed [dict get $record typed]
                set fields [lindex [dict get [lindex $typed 1] fields] 1]
                if {[dict exists $fields package_model]} {set recipe [::GX::nativeWorkspaceJsonEncode [dict get $fields package_model]]}
            }
            if {$recipe eq {}} {error {No component model or compatible package definition is available.}}
            ::GX::modulePublicApiActivate domain.electronics COMPONENT_PACKAGE_GEOMETRY_API_v1
            ::GX::ComponentPackageGeometry::prepare $recipe $out
            set layer [dict create color_array ComponentColor]
        }
        set handle [::GX::native3DViewportCreate $view.canvas]
        if {[get [dict get $mounts $panel entry fields] component_kind] eq {heatsink}} {
            ::GX::native3DViewportConfigure $handle [dict create lighting_ambient 0.68]
        }
        set sha [::GX::sha256File $out]
        ::GX::native3DViewportBind $handle [dict create kind managed_artifact module viewer.engine_3d provider engine_3d \
            allocation_id [dict get $allocation id] path $out sha256 $sha format $format layer $layer source_identity \
            [dict create api_id SCIENTIFIC_LIBRARY_MANAGER_API_v1 reference [dict get $mounts $panel identity] sha256 [dict get $mounts $panel digest]]]
        pack $view.canvas -fill both -expand 1
        destroy $view.open
        dict set mounts $panel viewport $handle
        dict set mounts $panel allocation $allocation
    } why]} {
        if {$handle ne {}} {catch {::GX::native3DViewportRelease $handle}}
        release $allocation
        if {[winfo exists $view.open]} {$view.open configure -text {Retry loading model};$view.open state !disabled}
        if {[winfo exists $view.error]} {destroy $view.error}
        ttk::label $view.error -text $why -wraplength 700 -padding 8
        pack $view.error -anchor w
    }
}

proc ::GX::ElectronicsPreview::dispose {panel actual} {
    variable mounts
    if {$panel ne $actual || ![dict exists $mounts $panel]} return
    set state [dict get $mounts $panel]
    dict unset mounts $panel
    if {[dict exists $state thumbnail]} {catch {image delete [dict get $state thumbnail]}}
    if {[dict get $state viewport] ne {}} {catch {::GX::native3DViewportRelease [dict get $state viewport]}}
    if {[dict get $state allocation] ne {}} {release [dict get $state allocation]}
}
