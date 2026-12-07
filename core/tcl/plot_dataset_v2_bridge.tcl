#!/usr/bin/env tclsh
# GX-TXT public standard_octave -> PLOT_DATASET_API_v2 bridge v1
# SPDX-License-Identifier: GPL-3.0-or-later

fconfigure stdout -buffering none -translation lf -encoding utf-8
namespace eval ::GXPlotDatasetV2Bridge {variable request $::argv}

proc bridgeError {message} {
    puts "ERROR\t[binary encode base64 -maxlen 0 [encoding convertto utf-8 $message]]"
    flush stdout
}
proc bridgeEncode {value} {
    return [binary encode base64 -maxlen 0 [encoding convertto utf-8 $value]]
}
proc bridgeReadNode {fd} {
    if {[gets $fd line] < 0} {error "unexpected end of PlotSpec transport"}
    set parts [split $line \t]
    set type [lindex $parts 0]
    switch -- $type {
        S {
            set raw [lindex $parts 1]
            if {$raw eq ""} {return ""}
            return [encoding convertfrom utf-8 [binary decode base64 $raw]]
        }
        D {
            set count [lindex $parts 1]
            if {![string is integer -strict $count] || $count < 0} {error "invalid PlotSpec dict count"}
            set out [dict create]
            for {set i 0} {$i < $count} {incr i} {
                set key [bridgeReadNode $fd]
                dict set out $key [bridgeReadNode $fd]
            }
            return $out
        }
        L {
            set count [lindex $parts 1]
            if {![string is integer -strict $count] || $count < 0} {error "invalid PlotSpec list count"}
            set out {}
            for {set i 0} {$i < $count} {incr i} {lappend out [bridgeReadNode $fd]}
            return $out
        }
        default {error "invalid PlotSpec transport node '$type'"}
    }
}
proc bridgeVariantDestination {module graph variant} {
    if {![info exists ::env(GXTXT_PROGRESS_MODULE_ID)] || $::env(GXTXT_PROGRESS_MODULE_ID) ne $module ||
        ![::GX::plotVariantSupports $module $graph] || ![::GX::plotVariantExists $module $graph $variant] ||
        [::GX::plotVariantDataModel $module $graph] ne "module_cache"} {
        error {The PNG destination must be a registered module-cache variant of the running module}
    }
    set destination [::GX::plotVariantArtifact $module $graph $variant]
    if {[file isdirectory $destination] || [string tolower [file extension $destination]] ne ".png"} {
        error {Module variant output requires a PNG file destination}
    }
    return $destination
}

proc bridgePngSize {path} {
    set stream [open $path rb]
    try {set header [read $stream 24]} finally {close $stream}
    if {[binary scan $header H16x4a4II signature chunk width height] != 4 ||
        $signature ne "89504e470d0a1a0a" || $chunk ne "IHDR" || $width < 1 || $height < 1} {
        error {The Plot Dataset renderer did not produce a valid PNG header}
    }
    return [list $width $height]
}

proc bridgePublishVariantPng {artifact destination expected} {
    lassign $expected width height
    set dimensions [dict create width_px $width height_px $height]
    if {[file isdirectory $destination]} {error {Module variant PNG destination is a directory}}
    set channel [file tempfile tmp [file join [file dirname $destination] .variant-png-]]
    close $channel
    set stage "$tmp.capture"
    try {
        if {[bridgePngSize $artifact] ne $expected} {
            ::GX::modulePublicApiActivate plot.dataset PLOT_DATASET_API_v3
            ::GX::PlotDatasetAPIv3::captureForArtifact $artifact $stage $dimensions
            set image [file join $stage graph.png]
            set actual [bridgePngSize $image]
            if {$actual ne $expected} {
                error "Module variant requested [join $expected x] pixels. The renderer produced [join $actual x]."
            }
        } else {
            file copy -force -- $artifact $tmp
            set image $tmp
        }
        file rename -force -- $image $destination
    } finally {
        file delete -force -- $stage $tmp
    }
}

proc bridgePersistSession {session} {
    set metadata [file join $session metadata]
    file mkdir $metadata
    ::GX::writeManifest [file join $metadata manifest.ini]
    # Reuse the original Script Bridge notification consumed by Plots Refresh.
    # Publish it only after the authoritative manifest was successfully saved.
    set fd [open [file join $metadata .script_bridge_graph_update] w]
    try {puts $fd plot_dataset_v2} finally {close $fd}
}

if {[catch {
    if {[llength $argv] ni {8 9 14}} {
        error "plot.dataset bridge requires SESSION ACTION KIND SOURCE_VARIANT GRAPH_ID VARIANT_ID RENDER REQUEST_FILE ?PROVIDER_KEY? ?MODULE GRAPH VARIANT WIDTH HEIGHT?"
    }
    lassign $argv session action kind sourceVariant graphId variantId doRender requestPath providerKey
    set session [file normalize $session]
    if {![file isdirectory $session]} {error "GX-TXT session does not exist: $session"}
    if {$action ni {create ensure render rerender}} {error "action must be create, ensure, render or rerender"}
    if {$kind ni {base variant}} {error "kind must be base or variant"}
    if {$doRender ni {0 1}} {error "render option must be boolean"}

    # Framework bootstrap is owned by this CORE executable bridge.  Octave
    # consumers only use this public command and never source desktop/private
    # Tcl entrypoints themselves.
    set root [file normalize [file join [file dirname [info script]] .. ..]]
    set argv0 __gxtxt_plot_dataset_bridge__
    source [file join $root gxtxt_pipeline.tcl]
    ::GX::defaults
    ::GX::loadModuleCatalog
    set ::GX::currentSession [file normalize [lindex $::GXPlotDatasetV2Bridge::request 0]]
    set manifest [file join $::GX::currentSession metadata manifest.ini]
    if {[file isfile $manifest]} {::GX::loadManifest $manifest}
    ::GX::loadDatasetRegistry $::GX::currentSession

    set descriptor [::GX::moduleField plot.dataset descriptor ""]
    if {$descriptor eq ""} {error "plot.dataset is not installed"}
    set desc [::GX::parseIni $descriptor]
    set entry [::GX::descriptorValue $desc public_api.PLOT_DATASET_API_v2 entrypoint ""]
    if {$entry eq ""} {error "plot.dataset does not publish PLOT_DATASET_API_v2"}
    source [file join [file dirname $descriptor] api plot_dataset_api_v1.tcl]
    source [file join [file dirname $descriptor] $entry]

    # Bootstrap/declaration files legitimately use ordinary top-level names
    # such as kind. Decode the unchanged public request only after all sourcing;
    # never let those temporary globals replace a validated caller argument.
    lassign $::GXPlotDatasetV2Bridge::request session action kind sourceVariant graphId variantId doRender requestPath providerKey
    set session [file normalize $session]

    set moduleVariant [lrange $::GXPlotDatasetV2Bridge::request 9 11]
    set expectedSize [lrange $::GXPlotDatasetV2Bridge::request 12 13]
    if {[llength $moduleVariant]} {
        if {$action ne "ensure" || !$doRender} {error {Module variant output requires a rendered ensure request}}
        foreach pixels $expectedSize {
            if {![string is integer -strict $pixels] || $pixels < 1} {error {Invalid resolved module variant PNG dimensions}}
        }
        set destination [bridgeVariantDestination {*}$moduleVariant]
    }

    set spec ""
    if {$requestPath ne ""} {
        set fd [open $requestPath r]
        fconfigure $fd -encoding utf-8 -translation lf
        try {set spec [bridgeReadNode $fd]} finally {close $fd}
    }

    if {$action eq "ensure"} {
        if {$spec eq "" || $kind ne "variant" || $providerKey eq ""} {
            error "ensure requires a PlotSpec, kind=variant, and a stable provider_key"
        }
        ::GX::PlotDatasetAPIv2::validateSpec $spec
        set requestedGraph [dict get $spec graph_id]
        if {$graphId ne "" && $graphId ne $requestedGraph} {error "ensure graph_id disagrees with PlotSpec"}
        set found [::GX::plotVariantFindProviderKey plot.dataset $requestedGraph $providerKey]
        if {$found eq "" && $variantId ne "" && [::GX::plotVariantExists plot.dataset $requestedGraph $variantId]} {
            set priorKey [::GX::plotVariantField plot.dataset $requestedGraph $variantId provider_key ""]
            if {$priorKey eq ""} {set found $variantId}
        }
        if {$found eq ""} {
            set ref [::GX::PlotDatasetAPIv2::createPlotFromSpec $spec variant $sourceVariant]
        } else {
            set ref [dict create module_id plot.dataset graph_id $requestedGraph variant_id $found]
        }
        ::GX::plotVariantSet plot.dataset $requestedGraph [dict get $ref variant_id] [dict create provider_key $providerKey]
        bridgePersistSession $session
        if {$doRender} {set operationResult [::GX::PlotDatasetAPIv2::render $ref]}
    } elseif {$action eq "create"} {
        if {$spec eq ""} {error "create requires a PlotSpec"}
        set ref [::GX::PlotDatasetAPIv2::createPlotFromSpec $spec $kind $sourceVariant]
        bridgePersistSession $session
        if {$doRender} {set operationResult [::GX::PlotDatasetAPIv2::render $ref]}
    } else {
        if {$graphId eq ""} {error "$action requires graph_id"}
        set ref [dict create module_id plot.dataset graph_id $graphId variant_id $variantId]
        if {$spec ne ""} {
            ::GX::PlotDatasetAPIv2::applySpec $ref $spec
            bridgePersistSession $session
        }
        if {$action eq "render"} {
            set operationResult [::GX::PlotDatasetAPIv2::render $ref]
        } else {
            set operationResult [::GX::PlotDatasetAPIv2::rerender $ref]
        }
    }
    set artifacts [::GX::PlotDatasetAPIv2::artifacts $ref]
    set artifact [dict get $artifacts graph_artifact]
    set response [list RESULT [bridgeEncode [dict get $ref graph_id]] [bridgeEncode [dict get $ref variant_id]] \
        [bridgeEncode $artifact] [bridgeEncode [dict get $artifacts output_dir]] \
        [bridgeEncode [dict get $artifacts render_cache]] [bridgeEncode [dict get $artifacts summary]]]
    if {[llength $moduleVariant]} {
        bridgePublishVariantPng $artifact $destination $expectedSize
        lappend response [bridgeEncode $destination]
    }
    puts [join $response \t]
    flush stdout
} message options]} {
    bridgeError $message
    exit 2
}
