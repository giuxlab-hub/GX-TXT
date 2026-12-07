# Register the installed client only after an explicit Study Job request.
# SPDX-License-Identifier: GPL-3.0-or-later
proc registerStudyClient {here framework session expectedDevice expectedInode {kind piecewise}} {
    # Framework bootstrap executes global Tcl initializers. Keep the requested
    # mode, chosen Session directory and registry inputs in this local frame.
    set ::argv {}
    uplevel #0 [list source [file join $framework gxtxt_pipeline.tcl]]
    ::GX::configurationLoad
    file stat $session identity
    if {$identity(dev) ne $expectedDevice || $identity(ino) ne $expectedInode} {
        error {The original Session directory changed before registration.}
    }
    switch -- $kind {
        variational_formal {
            set filename variational_formal_job.py
            set title {Declared quadratic Lagrangian or Hamiltonian}
            set expectedHash 62e5030badc1199e6f1a2ab609549584023cf5d352f96c75ea50e621c7a7f0dc
        }
        laplace_pulse {
            set filename laplace_pulse_job.py
            set title {Formal Laplace transform of a rectangular pulse}
            set expectedHash c9a50dcd3a202174903440d3f80ec076be98eae0f558d3367afb1be87b623d90
        }
        fourier_function {
            set filename fourier_function_job.py
            set title {Store a finite Fourier Function}
            set expectedHash 9d1234c36511747e87fec2c86b5a5c73566c106a86d497f5161ee2966751117d
        }
        laplace {
            set filename laplace_study_job.py
            set title {Unilateral Laplace transform}
            set expectedHash fe4b30d56851a01f6d4a648651fe895a69cda51675420a4635d12d6d6b438e84
        }
        legendre -
        variational {
            set filename variational_study_job.py
            set title [expr {$kind eq {legendre} ? {Legendre transform at one state} : {Lagrangian action and residual}}]
            set expectedHash 16953999dfe697006de3610fb107ba87833a8e3b86cd8e957ddaf6f934752e0d
        }
        fourier {
            set filename fourier_study_job.py
            set title {Fourier partial sums}
            set expectedHash c5e4ec6b593a14c6bc94216ae2df2e269435d6e944b99f73668bb850cc03b1a9
        }
        trigonometry {
            set filename trigonometry_study_job.py
            set title {Trigonometry and plane geometry}
            set expectedHash 9144c319e035716559c48aeac7a4b64fd3f123587e0cf12b0dbc236b4a7e5716
        }
        rlc {
            set filename rlc_study_job.py
            set title {Circuit and transfer frequency response}
            set expectedHash fbba71ee84fa415b29c34598e956446bed35723685de14a5b34fedc65ace0927
        }
        accepted_fit {
            set filename accepted_polynomial_study_job.py
            set title {Bounded study of an accepted Curve Fitter polynomial}
            set expectedHash 17e4dbb4dca320b761bb9e42830370784c825cdf9bde36765dabc8197e639dc8
        }
        surface - surface_partials - surface_extrema {
            set filename physical_surface_study_job.py
            set title {Physical surface study}
            set expectedHash ab62c928a639c136025d4189e7c910d8541c00e9275ee0ef4e6128cedd84a0bd
        }
        piecewise {
            set filename piecewise_study_job.py
            set title {Piecewise Function study}
            set expectedHash 48971cbfd900902fa0835dc57ca08fd4f683f6463545884840bb7fe2d78da659
        }
        default {error {Unknown Function study.}}
    }
    set sourceFile [file join $here .. lib $filename]
    set installed [::GX::scriptRegistryReadChosenSource [file normalize $sourceFile]]
    set code [dict get $installed source]
    set hash [dict get $installed sha256]
    if {$hash ne $expectedHash} {error {The installed Study client changed.}}
    set id math_${kind}_study_[string range $hash 0 23]
    set reference session:$id
    set required {MATHEMATICS_EXPLORER_API_v1@1;MATHEMATICAL_MODEL_PROVIDER_API_v1@1;PLOT_DATASET_API_v4@4}
    if {$kind eq {accepted_fit}} {set required {MATHEMATICAL_MODEL_PROVIDER_API_v1@1;NUMERIC_API_v1@1}}
    if {$kind eq {surface_extrema}} {
        set title {Extrema of a closed voltage rectangle}
        set required {MATHEMATICS_EXPLORER_API_v1@1;MATHEMATICAL_MODEL_PROVIDER_API_v1@1}
    }
    if {$kind eq {surface_partials}} {
        set title {Sampled surface partial derivatives}
        set required {MATHEMATICAL_MODEL_PROVIDER_API_v1@1;NUMERIC_API_v1@1}
    }
    if {$kind eq {rlc}} {
        set required {DATASET_PUBLICATION_API_v2@2;MATHEMATICS_EXPLORER_API_v1@1;NUMERIC_API_v1@1;PLOT_DATASET_API_v4@4;SIGNAL_API_v1@1}
    }
    if {$kind in {fourier variational}} {set required {CURVE_SOURCE_API_v1@1;DATASET_PUBLICATION_API_v2@2;NUMERIC_API_v1@1;PLOT_DATASET_API_v4@4;UNIT_REGISTRY_API_v1@1}}
    if {$kind eq {legendre}} {set required {DATASET_PUBLICATION_API_v2@2;NUMERIC_API_v1@1}}
    if {$kind eq {laplace}} {set required {DATASET_PUBLICATION_API_v2@2;NUMERIC_API_v1@1;PLOT_DATASET_API_v4@4}}
    if {$kind eq {laplace_pulse}} {set required {MATHEMATICAL_MODEL_PROVIDER_API_v1@1}}
    if {$kind eq {variational_formal}} {set required {MATHEMATICAL_MODEL_PROVIDER_API_v1@1}}
    if {$kind eq {trigonometry}} {set required {NUMERIC_API_v1@1;UNIT_REGISTRY_API_v1@1}}
    if {$kind eq {fourier_function}} {set required {MATHEMATICAL_MODEL_PROVIDER_API_v1@1;NUMERIC_API_v1@1;CANONICAL_DATASET_API_v2@2}}
    if {![file exists [::GX::scriptRegistryPath session $id $session]]} {
        # A second window can register the same immutable version concurrently.
        if {[catch {::GX::scriptRegistrySave session $id $title $code \
                [dict create language Python required_apis $required] $session} reason] &&
            ![file exists [::GX::scriptRegistryPath session $id $session]]} {error $reason}
    }
    set m [::GX::scriptRegistryDescribe $reference $session]
    if {[dict get $m sha256] ne $hash || [dict get $m language] ne {Python} ||
        [dict get $m kind] ne {script} || [dict get $m explicit_apis] ne $required} {
        error {The registered Study client differs from the installed version.}
    }
    set expected {}
    foreach key {sha256 revision record_sha256 owner_context} {dict set expected expected_$key [dict get $m $key]}
    return [dict create reference $reference expected_script $expected]
}

set here [file dirname [file normalize [info script]]]
if {[catch {set result [registerStudyClient $here {*}$argv]} reason]} {
    puts [dict create ok 0 error $reason]
    exit 1
}
puts [dict create ok 1 result $result]
