# SPDX-License-Identifier: GPL-3.0-or-later
# Read-only presentation of a live process-owned temporary artifact. No Session,
# Dataset, Workspace, scene persistence or new rendering/storage authority.
proc ::GX::_native3DManagedArtifactIdentity {source {allocation {}}} {
    if {$::GX::DatasetPrivate::activeContext ne {}} {error {Managed artifact binding requires the trusted user/admin host}}
    foreach field {kind module provider allocation_id path sha256 format source_identity} {if {![dict exists $source $field]} {error "Managed artifact binding requires '$field'"}}
    foreach field [dict keys $source] {if {$field ni {kind module provider allocation_id path sha256 format source_identity layer view}} {error "Unsupported managed artifact field '$field'"}}
    if {$allocation eq {}} {set allocation [resourceManagementInspect [dict get $source allocation_id]]}
    if {[dict get $allocation id] ne [dict get $source allocation_id] || ![dict get $allocation managed] || [dict get $allocation kind] ne {directory} || [dict get $allocation owner_pid]!=[pid] || ![dict get $allocation owner_alive] || [dict get $allocation released] || [dict get $allocation removed]} {error {Managed artifact requires a live directory allocation owned by this host process}}
    set root [file normalize [dict get $allocation path]]
    file lstat $root status
    if {$status(type) ne {directory} || [list $status(dev) $status(ino)] ne [dict get $allocation identity]} {error {Managed artifact allocation identity changed}}
    set raw [dict get $source path]
    if {[file pathtype $raw] ne {absolute}} {error {Managed artifact path must be absolute within its allocation}}
    if {[regexp {(^|/)\.\.?(/|$)} $raw]} {error {Managed artifact paths must be canonical without dot components}}
    set path [file normalize $raw]
    if {![string match "$root/*" $path]} {error {Managed artifact escapes its allocation}}
    set probe $raw
    while {1} {
        file lstat $probe status
        if {$status(type) eq {link}} {error {Managed artifact paths cannot contain symlinks}}
        set parent [file dirname $probe]
        if {$parent eq $probe} break
        set probe $parent
    }
    set probe $path
    while {1} {
        file lstat $probe status
        if {$status(type) eq {link}} {error {Managed artifact paths cannot contain symlinks}}
        if {$probe eq $root} break
        set probe [file dirname $probe]
    }
    file lstat $path status
    if {$status(type) ne {file} || $status(nlink)!=1 || $status(size)<1 || $status(size)>16777216} {error {Managed artifact requires one regular file of at most16 MiB}}
    set sha [string tolower [dict get $source sha256]]
    if {![regexp {^[0-9a-f]{64}$} $sha] || [sha256File $path] ne $sha} {error {Managed artifact SHA-256 changed}}
    if {[dict get $source format] ni {vtp vtu vti stl obj step}} {error {Managed artifact requires an existing native geometry format}}
    set identity [dict get $source source_identity]
    if {[catch {dict size $identity}] || [dict size $identity]>4} {error {Managed artifact source identity must be a bounded dictionary}}
    foreach field {api_id reference sha256} {if {![dict exists $identity $field]} {error "Managed artifact source identity requires '$field'"}}
    dict for {key value} $identity {
        if {$key ni {api_id reference sha256 revision} || [string length $value]>512 || [regexp {[\x00\r\n]} $value]} {error {Invalid managed artifact source attribution}}
    }
    if {![regexp {^[A-Z][A-Z0-9_]*_v[0-9]+$} [dict get $identity api_id]] || ![regexp {^[0-9a-fA-F]{64}$} [dict get $identity sha256]] || [dict get $identity reference] eq {}} {error {Invalid managed artifact source API/reference/SHA}}
    return [dict create allocation_id [dict get $allocation id] root $root allocation_identity [dict get $allocation identity] path $path sha256 $sha source_identity $identity]
}
proc ::GX::_native3DManagedArtifactScene {source} {
    set identity [_native3DManagedArtifactIdentity $source]
    set module [dict get $source module];set provider [dict get $source provider]
    set presentation [datasetPublicationV2DictDefault $source layer {}]
    foreach field [dict keys $presentation] {if {$field ni {scalar_array scalar_coloring colormap scalar_range color_array representation base_color line_width point_size opacity visible}} {error "Unsupported managed artifact presentation '$field'"}}
    set geometryKind [expr {[dict get $source format] eq {step} ? {geometry} : {surface}}]
    set layer [viewerLayerPrepare $module $provider managed_artifact [dict merge $presentation [dict create \
        kind $geometryKind source_mode artifact resource_path [dict get $identity path] sha256 [dict get $identity sha256] \
        format [dict get $source format] format_version 1]] [dict create temporary_root [dict get $identity root]]]
    dict set layer absolute_path [dict get $identity path]
    set fields [datasetPublicationV2DictDefault $source view {}]
    foreach field [dict keys $fields] {
        if {$field ni {camera_position camera_target camera_up projection orthographic_height near_clip far_clip axes_world orientation_indicator_visible navigation_cube_visible background_rgb background_bottom_rgb background_gradient lighting lighting_ambient lighting_diffuse lighting_specular lighting_direction lighting_color lighting_intensity}} {error "Unsupported managed artifact view '$field'"}
    }
    set view [viewerSceneValidate $module $provider $fields]
    set attribution [dict get $identity source_identity]
    set caption "Managed source geometry · display only · [dict get $attribution reference]"
    set scene [dict create layers [dict create managed_artifact $layer] view $view caption $caption source_identity $attribution publication 0]
    return [dict create scene [native3DScenePrepare $scene] identity $identity]
}

# Retained compound display uses registered Dataset payloads and derived
# geometry in the active Session cache. The existing renderer owns all layers.
proc ::GX::_native3DRetainedLayerScene {source} {
    if {$::GX::DatasetPrivate::activeContext ne {}} {error {Retained layers require the trusted GUI host.}}
    if {[lsort [dict keys [dict remove $source initial_fit initial_camera unavailable_policy]]] ne {caption directory kind layers}} {error {Invalid retained layer source.}}
    set unavailable [datasetPublicationV2DictDefault $source unavailable_policy strict]
    if {$unavailable ni {strict omit}} {error {Invalid retained layer availability policy.}}
    set session [sessionInspectionCurrentSession]
    set cache [file join $session cache]
    set root [dict get $source directory]
    if {[file normalize $root] ne $root || ![string match "$cache/*" $root]} {
        error {Retained geometry must belong to the active Session cache.}
    }
    for {set p $root} {$p ne $session} {set p [file dirname $p]} {
        if {[file type $p] ne {directory}} {error {Retained geometry cache ancestry must be ordinary directories.}}
    }
    set module viewer.engine_3d
    set provider engine_3d
    set view [viewerSceneValidate $module $provider [dict create axes_world 0 camera_position {500;460;380} camera_target {0;0;0} near_clip 0.02 far_clip 100000]]
    set paths {}
    set layers {}
    set seen {}
    set omitted {}
    foreach spec [dict get $source layers] {
        set id [dict get $spec id]
        if {![viewerIdValid $id] || [dict exists $seen $id]} {error {Duplicate or invalid retained layer identifier.}}
        dict set seen $id 1
        set format [dict get $spec format]
        if {$format ni {vtp vtu vti stl obj step}} {error {Unsupported retained layer geometry format.}}
        set sha [dict get $spec sha256]
        if {![regexp {^[a-f0-9]{64}$} $sha]} {error {Retained layers require pinned geometry.}}
        set registry {}
        set label [datasetPublicationV2DictDefault $spec dataset_id [datasetPublicationV2DictDefault $spec artifact $id]]
        try {
            if {[dict exists $spec dataset_id]} {
                set sourceSession $session
                if {[dict exists $spec experiment_id]} {
                    set experiment [dict get $spec experiment_id]
                    set project [datasetPublicationV2DictDefault [parseIni [file join $session metadata manifest.ini]] project_link.project_id {}]
                    if {$project eq {} || [projectMembershipField $experiment project_id {}] ne $project} {
                        error {Retained geometry experiment is outside the active Project.}
                    }
                    set sourceSession [projectMembershipField $experiment session_path {}]
                    if {$sourceSession eq {}} {error {Retained geometry experiment is unavailable.}}
                }
                set registry [datasetRegistryPath $sourceSession]
                set data [sessionInspectionDatasetPayload [dict get $spec dataset_id] $sourceSession]
                set actualFormat [string tolower [dict get $data format]]
                if {$actualFormat eq {stp}} {set actualFormat step}
                if {[dict get $data sha256] ne $sha || $actualFormat ne $format} {
                    error {The geometry Dataset differs from its pinned revision.}
                }
                set path [dict get $data path]
            } else {
                set name [dict get $spec artifact]
                if {![regexp {^[a-zA-Z0-9_.-]+\.(vtp|vtu|vti|stl|obj|step)$} $name] ||
                    [file extension $name] ne ".$format"} {error {Invalid derived geometry filename.}}
                set path [file join $root $name]
            }
            if {![file isfile $path] || [file type $path] ne {file} ||
                [_sessionInspectionVerifiedDigest $session $path $sha] ne $sha} {
                error {The retained geometry file is missing or changed.}
            }
        } on error {message options} {
            if {$unavailable eq {strict}} {return -options $options $message}
            lappend omitted [dict create resource $label message $message]
            continue
        }
        if {$registry ne {} && $registry ni $paths} {lappend paths $registry}
        set layer [dict merge [native3DPreviewLayer] [dict create kind [expr {$format eq {step} ? {geometry} : {surface}}] source_mode artifact \
            absolute_path $path resource_path $path sha256 $sha format $format format_version 1 \
            base_color [dict get $spec color] opacity [dict get $spec opacity] representation surface \
            visible 1 line_width [datasetPublicationV2DictDefault $spec line_width 1] point_size 4 \
            layer_order [dict size $layers] attributes {} scalar_coloring 0]]
        set colorArray [datasetPublicationV2DictDefault $spec color_array {}]
        if {$colorArray ne {}} {
            if {$format ni {vtp vtu vti} || ![viewerIdValid $colorArray]} {error {Invalid retained direct color array.}}
            dict set layer color_array $colorArray
        }
        if {[dict exists $spec transform]} {
            set matrix [dict get $spec transform]
            if {[llength $matrix]!=16} {error {A retained placement must be affine.}}
            foreach v $matrix {if {![string is double -strict $v] || ![expr {abs(double($v)) < Inf}]} {error {A retained placement must be finite.}}}
            foreach {i n} {3 0 7 0 11 0 15 1} {if {[lindex $matrix $i]!=$n} {error {A retained placement must be affine.}}}
            dict set layer local_transform [join $matrix {;}]
        }
        dict set layers $id $layer
        lappend paths $path
    }
    if {![dict size $layers]} {
        if {$omitted ne {}} {return [dict create scene {} omitted_layers $omitted]}
        error {This scene has no available geometry.}
    }
    set fit [datasetPublicationV2DictDefault $source initial_fit 0]
    if {![string is boolean -strict $fit]} {error {Retained scene initial_fit must be boolean.}}
    if {$fit} {dict set view initial_fit_scene 1}

    set scene [dict create layers $layers view $view caption [dict get $source caption] publication 0]
    return [dict create scene [native3DScenePrepare $scene] paths $paths witness [_datasetPreviewFileWitness $paths] omitted_layers $omitted \
        identity [lmap layer [dict values $layers] {list [dict get $layer absolute_path] [dict get $layer sha256]}]]
}


# Compound presentation shares the same owned temporary directory and validation
# as a single artifact. Layer order, point glyphs and scalar filters remain
# native renderer properties. No registered Session scene is modified.
proc ::GX::_native3DManagedLayerScene {source} {
    foreach key [dict keys $source] {
        if {$key ni {kind module provider allocation_id layers caption session_token initial_fit}} {error "Unsupported managed scene field '$key'"}
    }
    set module [dict get $source module]
    set provider [dict get $source provider]
    if {[dict exists $source session_token] && [dict get $source session_token] ne [interactiveDocumentSessionToken]} {
        error {The scene belongs to a previous Session.}
    }
    set specs [dict get $source layers]
    if {![dict size $specs] || [dict size $specs]>32} {error {A managed scene requires 1–32 layers.}}
    # The ledger witness makes release visible even when resource retention
    # keeps the files on disk. A changed ledger forces full authority validation.
    set ledger [file normalize [file join [resourceManagementRoot] registry.sqlite3]]
    set ledgerPaths [list $ledger $ledger-wal]
    set ledgerBefore {}
    catch {set ledgerBefore [_datasetPreviewFileWitness $ledgerPaths 1]}
    set layers {}
    set identities {}
    set allocation [resourceManagementInspect [dict get $source allocation_id]]
    dict for {id spec} $specs {
        foreach key [dict keys $spec] {
            if {$key ni {path sha256 format source_identity layer}} {error "Unsupported managed scene artifact field '$key'"}
        }
        set fields [datasetPublicationV2DictDefault $spec layer {}]
        foreach key [dict keys $fields] {
            if {$key ni {kind scalar_array scalar_coloring colormap scalar_range color_array representation base_color line_width point_size
                opacity visible radius_array tube_radius isovalues layer_order}} {error "Unsupported managed scene layer field '$key'"}
        }
        set artifact [dict merge $spec [dict create kind managed_artifact module $module provider $provider allocation_id [dict get $source allocation_id]]]
        set identity [_native3DManagedArtifactIdentity $artifact $allocation]
        set path [dict get $identity path]
        set layer [viewerLayerPrepare $module $provider $id [dict merge {kind surface} $fields [dict create \
            source_mode artifact resource_path $path sha256 [dict get $identity sha256] \
            format [dict get $spec format] format_version 1]] [dict create temporary_root [dict get $identity root]]]
        dict set layer absolute_path $path
        dict set layers $id $layer
        dict set identities $id $identity
    }
    set paths [concat [lsort -unique [lmap item [dict values $identities] {dict get $item path}]] $ledgerPaths]
    set witness {}
    if {$ledgerBefore ne {} && ![catch {_datasetPreviewFileWitness $paths 1} candidate] &&
        [lrange $candidate end-1 end] eq $ledgerBefore} {set witness $candidate}
    set view [viewerSceneValidate $module $provider {axes_world 0 camera_position {4;5;4} camera_target {0;0;0}}]
    set fit [datasetPublicationV2DictDefault $source initial_fit 0]
    if {![string is boolean -strict $fit]} {error {Managed scene initial_fit must be boolean.}}
    if {$fit} {dict set view initial_fit_scene 1}
    set scene [dict create layers $layers view $view caption [dict get $source caption] publication 0]
    return [dict create scene [native3DScenePrepare $scene] identities $identities paths $paths witness $witness]
}
