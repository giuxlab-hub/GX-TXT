# SPDX-License-Identifier: GPL-3.0-only
# The C++ Workspace sends catalog commands. The trusted host owns Library
# access, viewport resources and cleanup under the Viewer lifetime.
namespace eval ::GX::PackageCatalogViewer {variable windows {}; variable serial 0}
namespace eval ::GX::ComponentPackageGeometry {
    variable tool [file normalize [file join [file dirname [info script]] .. native component-package]]
}

proc ::GX::ComponentPackageGeometry::prepare {recipeJson path} {
    variable tool
    ::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [exec $tool $path << $recipeJson]]
}

proc ::GX::PackageCatalogViewer::release {allocation} {
    if {$allocation eq {}} return
    ::GX::resourceManagementRelease $allocation
    ::GX::resourceManagementCleanup [list $allocation]
}

proc ::GX::PackageCatalogViewer::closed {window actual} {
    variable windows
    if {$actual ne $window || ![dict exists $windows $window]} return
    set allocation [dict get $windows $window allocation]
    dict unset windows $window
    release $allocation
}

proc ::GX::PackageCatalogViewer::refresh {window} {
    variable windows
    if {![dict exists $windows $window]} {
        dict set windows $window [dict create allocation {} choices {}]
        bind $window <Destroy> +[list ::GX::PackageCatalogViewer::closed $window %W]
    }
    set before [::GX::viewerGuiDesignValues $window]
    set query [string trim [dict get $before package_query]]
    set selected [dict get $before package_choice]
    set result [::GX::ScientificLibraryManagerAPIv1::domainRequest package_catalog {{}}]
    set choices {}
    foreach row [dict get $result packages] {
        set id [dict get $row id]
        set source [::GX::datasetPublicationV2DictDefault $row library {Built in}]
        set label "[dict get $row family] · [dict get $row name] — $source"
        if {[dict exists $row version]} {append label " [dict get $row version]"}
        if {$query ne {} && [string first [string tolower $query] [string tolower "$label $id"]]<0} continue
        if {[dict exists $choices $label]} {append label " ($id)"}
        dict set choices $label $id
    }
    dict set windows $window choices $choices
    set labels [dict keys $choices]
    ::GX::viewerGuiDesignChoicesSet $window package_choice $labels
    ::GX::viewerGuiDesignValueSet $window package_choice \
        [expr {$selected in $labels ? $selected : [lindex $labels 0]}]
    set status "[llength $labels] packages"
    if {[dict get $result warnings] ne {}} {append status " · [join [dict get $result warnings] { · }]"}
    ::GX::viewerGuiDesignTextSet $window catalog_status $status
}

proc ::GX::PackageCatalogViewer::inspect {window component} {
    variable windows
    variable serial
    set selected [dict get [::GX::viewerGuiDesignValues $window] package_choice]
    if {![dict exists $windows $window choices $selected]} {error {Choose a package to inspect.}}
    set identity [dict get $windows $window choices $selected]
    set json [format {{"id":%s}} [::GX::viewerDevelopmentJsonString $identity]]
    set info [::GX::ScientificLibraryManagerAPIv1::domainRequest package_catalog_preview $json]
    set resource [::GX::resourceManagementAllocate scientific_library [dict create kind directory lifetime viewer retention_seconds 0]]
    set path [file join [dict get $resource path] package.vtp]
    set generation [incr serial]
    dict set windows $window generation $generation
    set callback [list ::GX::PackageCatalogViewer::modelReady $window $component $generation $resource $path $info $identity $selected]
    set group [auto_execok setsid]
    # The geometry tool emits JSON. This fixed adapter returns the Job API's
    # status envelope only after a successful native write.
    set command [list {*}$group /bin/sh -c {"$1" "$2" >/dev/null && printf 'ok 1\n'} \
                     gxtxt-package-geometry $::GX::ComponentPackageGeometry::tool $path]
    set options [dict create timeout_ms 15000 max_bytes 16384 separate_stderr 1 \
                     process_group [expr {$group ne {}}] ui_lifetime 0 label {3D package geometry}]
    if {[catch {::GX::scriptJobAsync $command [dict get $info recipe_json] $callback $options} message options]} {
        release [dict get $resource id]
        return -options $options $message
    }
    ::GX::viewerGuiDesignTextSet $window catalog_status {Preparing package geometry…}
}

proc ::GX::PackageCatalogViewer::modelReady {window component generation resource path info identity selected result} {
    variable windows
    # The managed Job callback owns host-side artifact admission. The C++
    # worker only selected a logical package through the declared action.
    if {![dict exists $windows $window generation] || [dict get $windows $window generation]!=$generation ||
        ![::GX::viewerGuiDesignGuard $window]} {
        release [dict get $resource id]
        return
    }
    if {![dict get $result ok] || ![file isfile $path]} {
        release [dict get $resource id]
        set message [string trim [::GX::datasetPublicationV2DictDefault $result diagnostic_tail {}]]
        if {$message eq {}} {
            set message [::GX::datasetPublicationV2DictDefault $result error {Package geometry is unavailable.}]
        }
        ::GX::viewerGuiDesignTextSet $window catalog_status $message
        return
    }
    try {
        set sha [::GX::sha256File $path]
        ::GX::viewerGuiDesignNative3DSet $window $component [dict create kind managed_artifact \
            module viewer.engine_3d provider engine_3d allocation_id [dict get $resource id] \
            format vtp path $path sha256 $sha layer {color_array ComponentColor} \
            source_identity [dict create api_id SCIENTIFIC_LIBRARY_MANAGER_API_v1 reference $identity sha256 $sha]]
    } on error {message options} {
        release [dict get $resource id]
        ::GX::viewerGuiDesignTextSet $window catalog_status $message
        return
    }
    set previous [dict get $windows $window allocation]
    dict set windows $window allocation [dict get $resource id]
    release $previous
    set rows [list [list Family [dict get $info family]] [list Terminals [dict get $info pin_count]]]
    dict for {key value} [dict get $info parameters_mm] {
        lappend rows [list "[string totitle [string map {_ { }} $key]] (mm)" $value]
    }
    foreach {key label} {provenance Provenance source_url Source} {
        if {[dict get $info $key] ne {}} {lappend rows [list $label [dict get $info $key]]}
    }
    ::GX::viewerGuiDesignTableSet $window package_details $rows
    ::GX::viewerGuiDesignTextSet $window catalog_status $selected
}

proc ::GX::PackageCatalogViewer::command {window component action event} {
    if {[catch {
        switch -- $action {
            refresh {refresh $window}
            inspect {inspect $window $component}
        }
    } message]} {
        ::GX::viewerGuiDesignTextSet $window catalog_status $message
    }
}
