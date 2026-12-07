# SPDX-License-Identifier: GPL-3.0-or-later
namespace eval ::GX::PiecewiseStudy {
    variable states
    variable input
    variable serial 0
    variable lateCancel
    variable trigModes [dict create {Angle and phase shift} {angle {Angle} {Phase shift}} \
        {Inverse trigonometry} {inverse {Dimensionless input}} \
        {Cartesian to polar} {to_polar {X coordinate} {Y coordinate}} \
        {Polar to Cartesian} {to_cartesian {Angle} {Radius}} \
        {Triangle · cosine law} {sas {First side} {Second side} {Included angle}} \
        {Triangle · sine law} {asa {Side a opposite A} {Angle A} {Angle B}}]
    variable discoveryCache {}
    variable selectorWorker [file join [file dirname [info script]] study_selector_worker.tcl]
    variable registrar [file join [file dirname [info script]] piecewise_study_register.tcl]
}

source [file join [file dirname [info script]] legendre_state.tcl]
source [file join [file dirname [info script]] trigonometry_circle.tcl]
source [file join [file dirname [info script]] trigonometry_periodic.tcl]

proc ::GX::PiecewiseStudy::openStudy {w {kind piecewise} {topology series_rlc}} {
    variable states
    variable input
    variable serial
    if {$kind ni {piecewise accepted_fit surface rlc trigonometry fourier variational variational_formal legendre laplace}} {error {Unknown Study.}}
    set d ${w}.${kind}Study
    variable trigModes
    set trig [expr {$kind eq {trigonometry}}]
    set fourier [expr {$kind eq {fourier}}]
    set laplace [expr {$kind eq {laplace}}]
    set legendre [expr {$kind eq {legendre}}]
    set formal [expr {$kind eq {variational_formal}}]
    set variational [expr {$kind eq {variational}}]
    set surface [expr {$kind eq {surface}}]
    set acceptedFit [expr {$kind eq {accepted_fit}}]
    set rlc [expr {$kind eq {rlc}}]
    set parallel [expr {$rlc && $topology eq {parallel_rlc}}]
    set transfer [expr {$rlc && $topology eq {continuous_tf}}]
    if {$rlc && $topology ni {series_rlc parallel_rlc continuous_tf}} {error {Unknown Study topology.}}
    if {$parallel} {set d ${w}.parallelRlcStudy}
    if {$transfer} {set d ${w}.continuousTransferStudy}
    set first [expr {$rlc ? {resistance_ohm} : {dataset}}]
    if {$transfer} {set first numerator}
    if {$trig} {set first mode}
    if {$variational} {set first path_kind}
    if {$legendre} {set first coordinates.canvas.rows.label1}
    if {$formal} {set first model_kind}
    if {$laplace} {set first waveform}
    if {[winfo exists $d]} {raise $d;focus $d.inputs.$first;return}
    if {[catch {
        set session [::GX::sessionInspectionCurrentSession]
        set scope [::GX::MathematicsExplorer::sessionToken]
        file stat $session physical
    } reason]} {::GX::MathematicsExplorer::_notify $w $reason;return}
    toplevel $d
    # The coordinate grid measures its first row before the other controls
    # exist. Keep the dialog unmapped until Tk can size the complete layout.
    if {$legendre} {wm withdraw $d}
    set titleKey [expr {$transfer ? {continuous_tf} : ($parallel ? {parallel_rlc} : $kind)}]
    wm title $d [dict get {surface {Physical surface study} piecewise {Piecewise Function study} accepted_fit {Accepted fitted polynomial study}
        rlc {Series RLC frequency response} parallel_rlc {Parallel RLC current response}
        continuous_tf {Continuous transfer response} trigonometry {Trigonometry and plane geometry} fourier {Fourier partial sums}
        variational {Lagrangian action and residual} variational_formal {Declare a quadratic Function} legendre {Legendre transform at one state} laplace {Unilateral Laplace transform}} $titleKey]
    wm transient $d $w
    set states($d) [dict create kind $kind token [incr serial] session $session scope $scope device $physical(dev) inode $physical(ino) \
        revision {} active {} listener {} registration {} catalog {} catalogReady 0 resolving {} candidates {}]
    ttk::frame $d.inputs -padding {10 8}
    grid columnconfigure $d.inputs 1 -weight 1
    set row 0
    set fields {
        dataset {Function Dataset} {} samples {Maximum samples} 32 lower {Window start (optional)} {}
        upper {Window end (optional)} {} output_id {New Dataset ID prefix} {} title {Graph title} {Piecewise Function samples}
    }
    set editable {dataset samples lower upper}
    set provider function.piecewise_real_v1
    set note {Review runs a registered Session Job. Publish creates one Dataset per connected interval and a Graph.}
    set reviewLabel {Review intervals}
    set initialStatus {Select a Function and review its intervals.}
    if {$trig} {
        set fields {mode Calculation {Angle and phase shift} angle_unit {Angle unit} deg
                    first Angle 30 second {Phase shift} 0 third {Third input} 60 length_unit {Coordinate unit} m}
        set editable {mode angle_unit first second third length_unit}
        set reviewLabel Calculate
        set initialStatus {Enter the values and choose Calculate.}
        set note {Angles increase counterclockwise from positive X. Inverse functions return their principal values.}
    } elseif {$laplace} {
        set fields {waveform {Causal waveform} Exponential amplitude Amplitude 1 signal_unit {Signal unit} V
                    duration_s {Pulse duration T (s)} 1
                    damping_per_s {Damping a (1/s)} 2 angular_frequency_rad_per_s {Waveform w (rad/s)} 3
                    sigma {Re(s) (1/s)} 1 omega {Im(s) samples (rad/s)} {0 1 2 4 8}
                    output_id {New Dataset ID} {} title {Graph title} {Unilateral Laplace transform}}
        set editable {waveform amplitude signal_unit duration_s damping_per_s angular_frequency_rad_per_s sigma omega}
        set reviewLabel {Evaluate transform}
        set initialStatus {Enter the causal waveform and the complex coordinates to evaluate.}
        set note {Enter imaginary coordinates separated by spaces. The convergence domain is strict for a nonzero waveform.}
    } elseif {$formal} {
        set fields {model_kind Function {Lagrangian L(q,v)} coordinate {Coordinate label} q mass {Mass (kg)} 1 stiffness {Stiffness (kg/s²; N/m)} 1 output_id {New Function Dataset ID} {} title {Function title} {Quadratic Function}}
        set editable {model_kind coordinate mass stiffness}
        set reviewLabel {Review Function}
        set initialStatus {Choose a Function and review the declared model.}
        set note {One independent Cartesian coordinate; mass is positive and stiffness may have either sign. This declares a Function, not a solved trajectory or a single-state Dataset.}
    } elseif {$legendre} {
        set fields {output_id {New Dataset ID} {} title {Dataset title} {Legendre state}}
        set editable {}
        set reviewLabel {Evaluate state}
        set initialStatus {Enter the ordered position and velocity pairs, then evaluate the state.}
        set note {Each row is an independent Cartesian coordinate at the same instant. Mass must be positive. Stiffness can have either sign.}
        legendreTable $d
        grid $d.inputs.coordinates -row $row -columnspan 2 -sticky ew -pady {0 6}
        incr row
    } elseif {$variational} {
        set fields {path_kind {Path model or source} {Straight-line reference}
                    dataset {Source Dataset} {} x_variable_id {Time variable} {} y_variable_id {Displacement variable} {}
                    mass {Mass (kg)} 1 stiffness {Stiffness (N/m)} 1
                    initial_position {Initial position (m)} 0.75 initial_velocity {Initial velocity (m/s)} -0.5
                    duration {Duration from 0 s (s)} 3.141592653589793 sample_count {Output samples (3–512)} 65
                    final_position {Final position (m)} 4 interval_count {Velocity intervals (2–511)} 4
                    waypoint_index {Interior knot index (optional)} {} waypoint_position {Position at interior knot (m)} {}
                    output_id {New Dataset ID} {}
                    title {Graph title} {Lagrangian action and residual}}
        set editable {path_kind dataset x_variable_id y_variable_id mass stiffness initial_position initial_velocity duration sample_count final_position interval_count waypoint_index waypoint_position}
        set reviewLabel {Evaluate path}
        set initialStatus {Choose a path and evaluate its sampled action and residual.}
        set note {L = ½ m v² − ½ k q². The straight-line reference moves from 1 m to 3 m in 1 s. A Dataset trajectory uses 3–512 time-ordered measurements.}
    } elseif {$fourier} {
        set fields {dataset {Source Dataset} {} x_variable_id {Time variable} {} y_variable_id {Response variable} {}
                    period {Period (time variable unit)} 1 fit_order {Fitted harmonics} 2 retained_order {Retained orders (space-separated)} 1
                    output_id {New Dataset ID} {} title {Graph title} {Fourier partial sum}}
        set editable {dataset x_variable_id y_variable_id period fit_order retained_order}
        set reviewLabel {Fit and review}
        set initialStatus {Choose the sampled time and response variables.}
        set note {Enter one or more retained orders, such as 1 0 2. Order 0 is DC. Each partial sum uses coefficients from the same fit.}
    } elseif {$acceptedFit} {
        set fields {dataset {Accepted Function Dataset} {} fit_mode {Study} roots
            second_fit {Second accepted Function} {}
            lower {Lower bound} {} upper {Upper bound} {} fit_unit {Original predictor Unit} {}
            shape_metric {Equal-scale Euclidean metric (two Unit 1 axes)} 0}
        set editable {dataset fit_mode second_fit lower upper fit_unit shape_metric}
        set note {Use the predictor Unit shown in the stored Function. Search within its admitted evaluation interval. The report qualifies the bounded numerical result.}
        set reviewLabel {Find candidates}
        set initialStatus {Choose an accepted fitted Function and enter its study interval.}
    } elseif {$surface} {
        set fields {dataset {Function Dataset} {} x {X coordinates (V)} {} y {Y coordinates (1)} {}
                    style {Graph view} surface contour_levels {Contour levels (2–512)} 12 output_id {New Dataset ID} {} title {Graph title} {Sampled physical surface}}
        set editable {dataset x y}
        set provider function.physical_surface_v1
        set note {Enter increasing coordinates separated by spaces. For a 2D slice, choose hold X or hold Y and enter one coordinate on that axis.}
        set reviewLabel {Review grid}
        set initialStatus {Choose a physical Function and enter grid coordinates.}
    } elseif {$rlc} {
        dict set states($d) topology $topology
        set fields {resistance_ohm {Resistance (Ohm)} 100 inductance_h {Inductance (H)} 0.01
                    capacitance_f {Capacitance (F)} 1e-6 frequency_unit {Frequency unit} Hz
                    frequencies {Frequency samples} {10 30 100 300 1000 3000 10000}
                    output_id {New Dataset ID} {}}
        set editable {resistance_ohm inductance_h capacitance_f frequency_unit frequencies}
        if {$transfer} {
            set fields {numerator {Stage A numerator coefficients} {1} denominator {Stage A denominator coefficients} {1 1}
                        composition {Combination} {Single stage (A)} second_numerator {Stage B numerator coefficients} {1} second_denominator {Stage B denominator coefficients} {1}
                        frequency_unit {Frequency unit} Hz frequencies {Frequency samples} {0.1 0.3 1 3 10 30 100}
                        output_id {New Dataset ID} {} title {Graph title} {Continuous transfer response}}
            set editable {numerator denominator composition second_numerator second_denominator frequency_unit frequencies}
            set note {Enter each proper stage in descending powers of s (inverse seconds), up to order 2. Enter 2–512 positive, increasing frequencies.}
            dict set states($d) transferNote $note
        } elseif {$parallel} {
            lappend fields title {Graph title} {Parallel RLC resistor current response}
            set note {Enter increasing frequencies separated by spaces. A current source drives R, L and C in parallel. The Dataset contains the input impedance and the resistor current ratio Ir/Iin. The Bode graph shows its gain and phase.}
        } else {
            lappend fields title {Graph title} {Series RLC capacitor voltage response}
            set note {Enter increasing frequencies separated by spaces. The Dataset contains the input impedance and the capacitor voltage ratio Vc/Vin. The Bode graph shows voltage gain and phase.}
        }
        set reviewLabel {Review response}
        set initialStatus {Review the circuit before publishing the Dataset and Graph.}
        if {$transfer} {set initialStatus {Review the transfer response before publishing the Dataset and Graph.}}
    }
    if {$kind eq {piecewise}} {
        lappend fields extremaLowerClosed {Include window start in extrema} 1 extremaUpperClosed {Include window end in extrema} 1
        lappend editable extremaLowerClosed extremaUpperClosed
    }
    dict set states($d) editable $editable
    foreach {field label initial} $fields {
        set input($d,$field) $initial
        if {$field in {cascade extremaLowerClosed extremaUpperClosed shape_metric}} {
            ttk::checkbutton $d.inputs.$field -text $label -variable ::GX::PiecewiseStudy::input($d,$field)
            grid $d.inputs.$field -row $row -column 0 -columnspan 2 -sticky w -pady 2
            incr row
            continue
        }
        ttk::label $d.inputs.${field}Label -text $label
        if {$field eq {composition}} {
            ttk::combobox $d.inputs.$field -state readonly -width 28 -values {{Single stage (A)} {Cascade (A then B)} {Ideal parallel sum (A + B)} {Ideal parallel difference (A − B)} {Response quotient (A / B)}} -textvariable ::GX::PiecewiseStudy::input($d,$field)
        } elseif {$field eq {fit_mode}} {
            ttk::combobox $d.inputs.$field -state readonly -width 28 -values {roots extrema intersections integral shape} -textvariable ::GX::PiecewiseStudy::input($d,$field)
        } elseif {$field in {dataset second_fit}} {
            ttk::combobox $d.inputs.$field -state readonly -width 28 -textvariable ::GX::PiecewiseStudy::input($d,$field) \
                -postcommand [list ::GX::PiecewiseStudy::choices $d]
        } elseif {$field in {x_variable_id y_variable_id}} {
            ttk::combobox $d.inputs.$field -state readonly -width 28 -textvariable ::GX::PiecewiseStudy::input($d,$field) \
                -postcommand [list ::GX::PiecewiseStudy::sampledVariables $d]
            bind $d.inputs.$field <<ComboboxSelected>> [list ::GX::PiecewiseStudy::sampledVariables $d]
        } elseif {$field eq {model_kind}} {
            ttk::combobox $d.inputs.$field -state readonly -width 28 -values {{Lagrangian L(q,v)} {Hamiltonian H(q,p)}} -textvariable ::GX::PiecewiseStudy::input($d,$field)
        } elseif {$field eq {waveform}} {
            ttk::combobox $d.inputs.$field -state readonly -width 28 -values {Step Exponential {Damped sine} {Damped cosine} {Rectangular pulse (formal)}} -textvariable ::GX::PiecewiseStudy::input($d,$field)
        } elseif {$field eq {path_kind}} {
            ttk::combobox $d.inputs.$field -state readonly -width 28 -values {{Straight-line reference} {Dataset trajectory} {Solve initial-value problem} {Fixed-endpoint free particle}} -textvariable ::GX::PiecewiseStudy::input($d,$field)
        } elseif {$field in {mode angle_unit}} {
            set values [expr {$field eq {mode} ? [dict keys $trigModes] : {deg rad}}]
            ttk::combobox $d.inputs.$field -state readonly -width 28 -values $values -textvariable ::GX::PiecewiseStudy::input($d,$field)
        } elseif {$field eq {frequency_unit}} {
            ttk::combobox $d.inputs.$field -state readonly -width 28 -values {Hz rad/s} \
                -textvariable ::GX::PiecewiseStudy::input($d,$field)
        } elseif {$field eq {style}} {
            ttk::combobox $d.inputs.$field -state readonly -width 28 -values {surface mesh contour3 {hold X} {hold Y}} \
                -textvariable ::GX::PiecewiseStudy::input($d,$field)
        } else {ttk::entry $d.inputs.$field -width 28 -textvariable ::GX::PiecewiseStudy::input($d,$field)}
        grid $d.inputs.${field}Label -row $row -column 0 -sticky w -padx {0 8} -pady 2
        grid $d.inputs.$field -row $row -column 1 -sticky ew -pady 2
        incr row
    }
    pack $d.inputs -fill x
    ttk::label $d.note -text $note -wraplength 420
    pack $d.note -fill x -padx 10
    if {$surface} {
        ttk::labelframe $d.partials -text {Grid analysis} -padding {8 4}
        ttk::label $d.partials.xLabel -text {X grid coordinate}
        ttk::combobox $d.partials.x -state disabled -width 12
        ttk::label $d.partials.yLabel -text {Y grid coordinate}
        ttk::combobox $d.partials.y -state disabled -width 12
        ttk::label $d.partials.boundaryLabel -text {Endpoints}
        ttk::combobox $d.partials.boundary -state disabled -width 18 -values {{One-sided} {Unavailable}}
        $d.partials.boundary current 0
        ttk::button $d.partials.run -text {Evaluate partials} -state disabled -command [list ::GX::PiecewiseStudy::submit $d partials]
        ttk::button $d.partials.extrema -text {Find rectangle extrema} -state disabled -command [list ::GX::PiecewiseStudy::submit $d extrema]
        grid $d.partials.xLabel -row 0 -column 0 -sticky w -padx 2
        grid $d.partials.x -row 0 -column 1 -sticky ew -padx 2
        grid $d.partials.yLabel -row 0 -column 2 -sticky w -padx 2
        grid $d.partials.y -row 0 -column 3 -sticky ew -padx 2
        grid $d.partials.boundaryLabel -row 1 -column 0 -sticky w -padx 2
        grid $d.partials.boundary -row 1 -column 1 -sticky ew -padx 2
        grid $d.partials.run -row 1 -column 2 -columnspan 2 -sticky e -padx 2
        grid $d.partials.extrema -row 2 -column 0 -columnspan 4 -sticky w -padx 2 -pady {4 0}
        foreach field {x y boundary} {bind $d.partials.$field <<ComboboxSelected>> [list ::GX::PiecewiseStudy::partialChoiceChanged $d]}
        pack $d.partials -fill x -padx 10 -pady {5 0}
        ttk::button $d.korenParameters -text {Koren parameter study…} -command [list ::GX::PiecewiseStudy::korenParameterDialog $d]
        pack $d.korenParameters -anchor w -padx 10 -pady {3 0}
    }
    ttk::frame $d.buttons
    foreach {key caption command} {review {} review publish {Publish Graph} publish cancel {Cancel Job} cancel} {
        if {($trig || $acceptedFit) && $key eq {publish}} continue
        if {$key eq {review}} {set caption $reviewLabel}
        if {$legendre && $key eq {publish}} {set caption {Store state Dataset}}
        if {$formal && $key eq {publish}} {set caption {Store Function}}
        if {$command eq {cancel}} {set callback [list ::GX::PiecewiseStudy::cancel $d]
        } else {set callback [list ::GX::PiecewiseStudy::submit $d $command]}
        ttk::button $d.buttons.$key -text $caption -command $callback
        pack $d.buttons.$key -side left -padx {0 5}
    }
    if {$kind eq {piecewise}} {
        ttk::button $d.buttons.bounded -text {Find extrema} -state disabled -command [list ::GX::PiecewiseStudy::submit $d bounded_extrema]
        pack $d.buttons.bounded -side left
    }
    pack $d.buttons -anchor w -padx 10 -pady 6
    if {$fourier} {
        ttk::button $d.buttons.function -text {Store Function…} -state disabled \
            -command [list ::GX::PiecewiseStudy::functionDialog $d]
        pack $d.buttons.function -side left
    }
    ttk::label $d.status -text $initialStatus -wraplength 420
    pack $d.status -fill x -padx 10
    ttk::frame $d.result -padding {10 5}
    text $d.result.text -wrap word -height 7 -width 44 -takefocus 1 -state disabled
    ttk::scrollbar $d.result.scroll -command [list $d.result.text yview]
    $d.result.text configure -yscrollcommand [list $d.result.scroll set]
    pack $d.result.scroll -side right -fill y
    pack $d.result.text -fill both -expand 1
    pack $d.result -fill both -expand 1
    ttk::button $d.close -text Close -command [list destroy $d]
    # Reserve the footer before the variable-height status and scrollable report.
    pack $d.close -side bottom -before $d.inputs -anchor e -padx 10 -pady {0 6}
    bind $d <Escape> [list destroy $d]
    bind $d <Destroy> [list ::GX::PiecewiseStudy::closed $d %W]
    bind $d <Configure> [list ::GX::PiecewiseStudy::wrap $d %W %w]
    if {$trig} {
        ttk::button $d.buttons.circle -text {Unit circle…} -command [list ::GX::PiecewiseStudy::openCircle $d]
        ttk::button $d.buttons.periodic -text {Periodic curves…} -command [list ::GX::PiecewiseStudy::openPeriodic $d]
        set input($d,periodicFamily) sine
        dict set states($d) periodicSeries {}
        set input($d,projection) shifted
        dict set states($d) circleResult {}
        dict set states($d) activeMode $input($d,mode)
        bind $d.inputs.mode <<ComboboxSelected>> [list ::GX::PiecewiseStudy::trigonometryMode $d]
    }
    if {$surface} {lappend editable style}
    foreach field $editable {
        trace add variable input($d,$field) write [list ::GX::PiecewiseStudy::edited $d]
    }
    if {$fourier || $variational} {
        bind $d.inputs.dataset <<ComboboxSelected>> [list ::GX::PiecewiseStudy::sampledDataset $d]
    }
    if {!$rlc && !$trig && !$fourier && !$variational && !$legendre && !$formal && !$laplace} {choices $d}
    if {!$rlc && !$trig && !$fourier && !$variational && !$legendre && !$formal && !$laplace && [info exists ::GX::MathematicsAlgebra::pages($w)]} {
        set proof [dict get $::GX::MathematicsAlgebra::pages($w) shown]
        if {[dict exists $proof provider_id] && [eligible $kind [dict get $proof provider_id]] &&
            [dict exists $proof dataset_id]} {set input($d,dataset) [dict get $proof dataset_id]}
    }
    dict set states($d) catalog [::GX::datasetCatalogSubscribe [list ::GX::PiecewiseStudy::change $d] $session]
    controls $d
    if {$legendre} {
        update idletasks
        wm geometry $d "[winfo reqwidth $d]x[winfo reqheight $d]"
        wm deiconify $d
    }
    focus $d.inputs.$first
}

proc ::GX::PiecewiseStudy::trigonometryMode {d} {
    variable states
    variable input
    variable trigModes
    set previous [dict get $states($d) activeMode]
    set selected $input($d,mode)
    if {$previous eq $selected} return
    foreach field {first second third length_unit angle_unit} {
        dict set states($d) drafts $previous $field $input($d,$field)
    }
    if {[dict exists $states($d) drafts $selected]} {
        set fields [dict get $states($d) drafts $selected]
    } else {
        set right [expr {$input($d,angle_unit) eq {deg} ? 90.0 : acos(-1.0)/2}]
        set sixth [expr {$input($d,angle_unit) eq {deg} ? 30.0 : acos(-1.0)/6}]
        switch -- [lindex [dict get $trigModes $selected] 0] {
            angle {set values [list $sixth 0 {}]}
            inverse {set values {0.5 {} {}}}
            to_polar {set values {3 4 {}}}
            to_cartesian {set values [list $sixth 1 {}]}
            sas {set values [list 3 4 $right]}
            asa {set values [list 5 $right $sixth]}
        }
        set fields [dict create length_unit m]
        foreach field {first second third} value $values {dict set fields $field $value}
    }
    dict set states($d) activeMode $selected
    dict for {field value} $fields {set input($d,$field) $value}
}

proc ::GX::PiecewiseStudy::wrap {d actual width} {
    if {$d eq $actual && [winfo exists $d.status]} {
        foreach child {note status} {$d.$child configure -wraplength [expr {max(180,$width-24)}]}
    }
}

# The catalog provides candidate IDs only. Provider hints are captured in a
# separate managed process; the Study Job still performs full admission.
proc ::GX::PiecewiseStudy::cacheKey {d} {
    variable states
    return [list [dict get $states($d) session] [dict get $states($d) device] [dict get $states($d) inode]]
}
proc ::GX::PiecewiseStudy::eligible {kind provider} {
    if {$kind eq {accepted_fit}} {return [expr {$provider eq {function.accepted_polynomial_v1}}]}
    if {$kind eq {piecewise}} {return [expr {$provider eq {function.piecewise_real_v1}}]}
    return [expr {$provider in {function.physical_surface_v1 function.koren_static_6bx7_v1}}]
}
proc ::GX::PiecewiseStudy::sampledDataset {d} {
    variable input
    foreach field {x_variable_id y_variable_id} {set input($d,$field) {}}
    sampledVariables $d
}
proc ::GX::PiecewiseStudy::sampledVariables {d} {
    variable input
    variable states
    set ids {}
    set labels {}
    dict unset states($d) sampledSource
    if {$input($d,dataset) ne {}} {
        if {[catch {set schema [::GX::datasetVariableSchemaV3 $input($d,dataset)]} reason]} {
            $d.status configure -text $reason
        } else {
            if {![catch {::GX::datasetPreviewCacheSource $input($d,dataset)} source]} {
                dict set states($d) sampledSource $source
            }
            foreach row $schema {
                set id [dict get $row variable_id]
                if {[dict exists $row value_kind] && [dict get $row value_kind] in {string text}} continue
                lappend ids $id
                dict set labels $id [::GX::datasetPublicationV2DictDefault $row unit {}]
            }
        }
    }
    foreach field {x_variable_id y_variable_id} {
        $d.inputs.$field configure -values $ids
        if {$input($d,$field) ne {} && $input($d,$field) ni $ids} {set input($d,$field) {}}
    }
    foreach {key label} {x_variable_id {Time variable} y_variable_id {Response variable}} {
        set unit [::GX::datasetPublicationV2DictDefault $labels $input($d,$key) {}]
        if {[winfo exists $d.inputs.periodLabel] && $key eq {x_variable_id}} {
            $d.inputs.periodLabel configure -text [expr {$unit eq {} ? {Period (time variable unit)} : "Period ($unit)"}]
        } else {
            if {$key eq {y_variable_id} && [winfo exists $d.inputs.path_kind]} {set label {Displacement variable}}
            $d.inputs.${key}Label configure -text [expr {$unit eq {} ? $label : "$label ($unit)"}]
        }
    }
}

proc ::GX::PiecewiseStudy::choices {d} {
    variable states
    variable input
    variable discoveryCache
    if {![info exists states($d)]} return
    if {[catch {set catalog [::GX::datasetCatalogSnapshot [dict get $states($d) session]]} reason]} {
        $d.status configure -text $reason;return
    }
    if {[dict get $states($d) kind] in {fourier variational}} {
        set ids {}
        foreach row [dict get $catalog datasets] {lappend ids [dict get $row dataset_id]}
        $d.inputs.dataset configure -values [lsort -dictionary $ids]
        return
    }
    set candidates {}
    foreach row [dict get $catalog datasets] {
        if {[dict exists $row kind] && [dict get $row kind] eq {mathematical.function}} {lappend candidates [dict get $row dataset_id]}
    }
    dict set states($d) candidates $candidates
    dict set states($d) catalogReady [dict get $catalog projection_ready]
    set key [cacheKey $d]
    if {![dict exists $discoveryCache $key]} {dict set discoveryCache $key [dict create epoch 0 entries {}]}
    set entries [dict get $discoveryCache $key entries]
    set ids {};set waiting 0;set failures 0
    foreach id $candidates {
        if {![dict exists $entries $id]} {incr waiting;continue}
        if {[dict exists $entries $id error]} {incr failures;continue}
        if {[dict get $entries $id sampleable] && [eligible [dict get $states($d) kind] [dict get $entries $id provider_id]]} {lappend ids $id}
    }
    $d.inputs.dataset configure -values [lsort -dictionary $ids]
    if {[winfo exists $d.inputs.second_fit]} {
        $d.inputs.second_fit configure -values [lsort -dictionary $ids]
        if {$input($d,second_fit) ne {} && $input($d,second_fit) ni $ids && [dict exists $entries $input($d,second_fit)]} {
            set input($d,second_fit) {}
        }
    }
    if {$input($d,dataset) ne {} && $input($d,dataset) ni $ids && [dict exists $entries $input($d,dataset)]} {set input($d,dataset) {}}
    if {[dict get $states($d) active] eq {} && [dict get $states($d) revision] eq {}} {
        if {![dict get $catalog projection_ready] || $waiting} {
            $d.status configure -text {Discovering compatible Function Datasets…}
        } elseif {$failures} {
            $d.status configure -text {Some Function Datasets could not be inspected. Refresh the Session catalog to retry.}
        } elseif {![llength $ids]} {
            $d.status configure -text {No compatible Function Datasets are available in this Session.}
        } else {
            $d.status configure -text [dict get {surface {Choose a physical Function and enter grid coordinates.}
                piecewise {Choose a piecewise Function and review its intervals.}
                accepted_fit {Choose an accepted fitted Function and enter its study interval.}} [dict get $states($d) kind]]
        }
    }
    if {[dict get $states($d) kind] eq {surface}} {
        set koren [expr {[selectedProvider $d] eq {function.koren_static_6bx7_v1}}]
        $d.inputs.xLabel configure -text [expr {$koren ? {vak coordinates (V)} : {X coordinates (V)}}]
        $d.inputs.yLabel configure -text [expr {$koren ? {vgk coordinates (V)} : {Y coordinates (1)}}]
    }
    controls $d
    if {[dict get $catalog projection_ready] && [dict get $states($d) resolving] eq {}} {
        foreach id $candidates {
            if {![dict exists $entries $id]} {discover $d $id;break}
        }
    }
}
proc ::GX::PiecewiseStudy::discover {d id} {
    variable states
    variable discoveryCache
    variable selectorWorker
    set key [cacheKey $d];set token [dict get $states($d) token]
    set epoch [dict get $discoveryCache $key epoch]
    dict set states($d) resolving $id
    set command [list {*}[auto_execok tclsh] $selectorWorker $::GX::scriptDir [dict get $states($d) session] \
        [dict get $states($d) device] [dict get $states($d) inode] $id]
    if {[catch {::GX::scriptJobAsync $command {} [list ::GX::PiecewiseStudy::discovered $d $token $key $epoch $id] \
            {timeout_ms 30000 max_bytes 16384 process_group 1 ui_lifetime 1 separate_stderr 1 label {Function capability lookup}}} reason]} {
        dict set states($d) resolving {}
        dict set discoveryCache $key entries $id [dict create provider_id {} error $reason]
        after idle [list ::GX::PiecewiseStudy::choices $d]
    }
}
proc ::GX::PiecewiseStudy::discovered {d token key epoch id response} {
    variable states
    variable discoveryCache
    if {![current $d $token]} return
    dict set states($d) resolving {}
    if {[dict exists $discoveryCache $key] && [dict get $discoveryCache $key epoch] == $epoch} {
        if {[dict get $response ok] && ![catch {set result [dict get $response result];dict get $result provider_id;dict get $result sampleable;dict get $result dataset_id}] &&
            [string is boolean -strict [dict get $result sampleable]] && [dict get $result dataset_id] eq $id} {
            dict set discoveryCache $key entries $id $result
        } else {
            set reason [expr {[dict exists $response error] ? [dict get $response error] : {Function lookup failed.}}]
            dict set discoveryCache $key entries $id [dict create provider_id {} error $reason]
        }
    }
    choices $d
}
proc ::GX::PiecewiseStudy::selectedProvider {d} {
    variable states
    variable input
    variable discoveryCache
    set key [cacheKey $d];set id $input($d,dataset)
    if {$id eq {} || $id ni [dict get $states($d) candidates] || ![dict exists $discoveryCache $key entries $id provider_id]} {return {}}
    set provider [dict get $discoveryCache $key entries $id provider_id]
    if {![eligible [dict get $states($d) kind] $provider] || ![dict exists $discoveryCache $key entries $id sampleable] || ![dict get $discoveryCache $key entries $id sampleable]} {return {}}
    return $provider
}
proc ::GX::PiecewiseStudy::change {d receipt} {
    variable states
    variable input
    if {![info exists states($d)]} return
    set kind [dict get $receipt change_kind]
    if {$kind eq {session} && ![current $d [dict get $states($d) token]]} {destroy $d;return}
    if {[dict get $states($d) kind] in {rlc trigonometry legendre variational_formal laplace}} return
    if {[dict get $states($d) kind] in {fourier variational}} {
        if {[dict get $states($d) kind] eq {variational} && $input($d,path_kind) ne {Dataset trajectory}} return
        set id $input($d,dataset)
        if {$id ne {} && ($kind in {session resync} || $id in [dict get $receipt dataset_ids] || $id in [dict get $receipt deleted])} {
            if {$id ni [dict get $receipt deleted] && [dict exists $states($d) sampledSource] &&
                ![catch {::GX::datasetPreviewCacheSource $id} source] &&
                $source eq [dict get $states($d) sampledSource]} {return}
            if {$id in [dict get $receipt deleted]} {set input($d,dataset) {}}
            edited $d
            sampledVariables $d
        }
        return
    }
    if {$kind in {session resync namespace} || [llength [dict get $receipt dataset_ids]] || [llength [dict get $receipt deleted]]} {
        variable discoveryCache
        set key [cacheKey $d]
        if {[dict exists $discoveryCache $key]} {
            dict update discoveryCache $key cached {dict incr cached epoch}
            if {$kind in {session resync}} {dict set discoveryCache $key entries {}} else {
                foreach id [concat [dict get $receipt dataset_ids] [dict get $receipt deleted]] {
                    if {[dict exists $discoveryCache $key entries $id]} {dict unset discoveryCache $key entries $id}
                }
            }
        }
        after idle [list ::GX::PiecewiseStudy::choices $d]
    } elseif {$kind eq {status} && ![dict get $states($d) catalogReady]} {choices $d}
    if {[dict get $states($d) kind] eq {accepted_fit} && $input($d,second_fit) ne {}} {
        if {$input($d,second_fit) in [dict get $receipt deleted]} {set input($d,second_fit) {}}
        if {$input($d,second_fit) in [dict get $receipt dataset_ids]} {edited $d}
    }
    if {$input($d,dataset) ne {} && $input($d,dataset) in [dict get $receipt deleted]} {set input($d,dataset) {}}
    if {$kind in {session resync namespace} || $input($d,dataset) in [dict get $receipt dataset_ids]} {edited $d}
}
proc ::GX::PiecewiseStudy::edited {d args} {
    variable states
    variable input
    if {![info exists states($d)]} return
    if {[dict get $states($d) kind] eq {rlc} && [dict get $states($d) topology] eq {continuous_tf}} {
        ::GX::FunctionViewer::setText $d.result.text {}
    }
    if {[dict get $states($d) kind] eq {surface}} {
        set provider [selectedProvider $d]
        set koren [expr {$provider eq {function.koren_static_6bx7_v1}}]
        $d.inputs.xLabel configure -text [expr {$koren ? {vak coordinates (V)} : {X coordinates (V)}}]
        $d.inputs.yLabel configure -text [expr {$koren ? {vgk coordinates (V)} : {Y coordinates (1)}}]
        set slice [expr {$input($d,style) in {{hold X} {hold Y}}}]
        $d.buttons.review configure -text [expr {$slice ? {Review slice} : {Review grid}}]
        if {[winfo exists $d.partials]} {
            foreach axis {x y} {$d.partials.$axis configure -values {}; $d.partials.$axis set {}}
            dict unset states($d) surfaceReviewSummary
            ::GX::FunctionViewer::setText $d.result.text {}
        }
    }
    if {[dict get $states($d) kind] eq {trigonometry}} {
        dict set states($d) circleResult {}
        dict set states($d) periodicSeries {}
        drawCircle $d
        drawPeriodic $d
        ::GX::FunctionViewer::setText $d.result.text {}
    }
    if {[dict get $states($d) kind] eq {fourier}} {
        dict unset states($d) publishedFit
        if {[winfo exists $d.function]} {destroy $d.function}
    }
    if {[dict get $states($d) kind] in {fourier variational variational_formal legendre laplace accepted_fit}} {::GX::FunctionViewer::setText $d.result.text {}}
    dict incr states($d) generation
    if {[dict get $states($d) revision] ne {}} {
        dict set states($d) revision {}
        $d.status configure -text [dict get {surface {The selection changed. Review the current grid again.}
            piecewise {The selection changed. Review its current intervals again.}
            rlc {The inputs changed. Review the current response again.} laplace {Inputs changed. Evaluate the current transform again.} legendre {Inputs changed. Evaluate the current state again.} variational_formal {Inputs changed. Review the declared Function again.} variational {Inputs changed. Evaluate the current path again.} fourier {Inputs changed. Fit and review the current samples again.} trigonometry {Inputs changed. Choose Calculate for the new values.}} [dict get $states($d) kind]]
    }
    if {[dict get $states($d) kind] eq {laplace}} {
        $d.status configure -text [expr {$input($d,waveform) eq {Rectangular pulse (formal)} ?
            {Review the pulse expression and its convergence domain.} : {Enter the causal waveform and the complex coordinates to evaluate.}}]
    }
    controls $d
}
proc ::GX::PiecewiseStudy::partialChoiceChanged {d} {
    variable states
    if {![info exists states($d)]} return
    if {[dict exists $states($d) surfaceReviewSummary]} {
        ::GX::FunctionViewer::setText $d.result.text [dict get $states($d) surfaceReviewSummary]
        if {[dict get $states($d) active] eq {}} {$d.status configure -text {Choose coordinates and evaluate the sampled partial derivatives.}}
    }
    controls $d
}
proc ::GX::PiecewiseStudy::controls {d} {
    variable states
    variable input
    set busy [expr {[dict get $states($d) active] ne {}}]
    if {[winfo exists $d.buttons.function]} {
        $d.buttons.function configure -state [expr {!$busy && [dict exists $states($d) publishedFit] ? {normal} : {disabled}}]
    }
    if {[winfo exists $d.korenParameters]} {
        if {[selectedProvider $d] eq {function.koren_static_6bx7_v1}} {pack $d.korenParameters -before $d.buttons -anchor w -padx 10 -pady {3 0}} else {pack forget $d.korenParameters}
        $d.korenParameters configure -state [expr {$busy ? {disabled} : {normal}}]
    }
    set trig [expr {[dict get $states($d) kind] eq {trigonometry}}]
    set selfContained 0
    if {[dict get $states($d) kind] eq {variational}} {
        set solved [expr {$input($d,path_kind) eq {Solve initial-value problem}}]
        set fixed [expr {$input($d,path_kind) eq {Fixed-endpoint free particle}}]
        set datasetPath [expr {$input($d,path_kind) eq {Dataset trajectory}}]
        set selfContained [expr {!$datasetPath}]
        foreach {field show} [list dataset $datasetPath x_variable_id $datasetPath y_variable_id $datasetPath \
                stiffness [expr {!$fixed}] initial_position [expr {$solved || $fixed}] initial_velocity $solved \
                duration [expr {$solved || $fixed}] sample_count $solved final_position $fixed interval_count $fixed \
                waypoint_index $fixed waypoint_position $fixed] {
            if {$show} {
                grid $d.inputs.$field
                grid $d.inputs.${field}Label
            } else {
                grid remove $d.inputs.$field $d.inputs.${field}Label
            }
        }
        $d.buttons.review configure -text [expr {$solved || $fixed ? {Solve and review} : {Evaluate path}}]
        if {$fixed} {
            $d.note configure -text {Free particle, L = ½ m v². Fix both endpoint positions. To fix a third position, enter an interior knot index and its position. Each velocity applies to one equal time interval.}
        } elseif {$solved} {
            $d.note configure -text {Integrate m q̈ = −k q with ode45. Relative tolerance 1e−9, absolute tolerance 1e−11 m and 1e−11 m/s. The output grid sets the resolution of the sampled action and residual.}
        } elseif {$datasetPath} {
            $d.note configure -text {L = ½ m v² − ½ k q². Select 3–512 time-ordered measurements.}
        } else {
            $d.note configure -text {L = ½ m v² − ½ k q². The prescribed straight-line reference moves from 1 m to 3 m in 1 s.}
        }
    }
    set laplace [expr {[dict get $states($d) kind] eq {laplace}}]
    if {$laplace} {
        set pulse [expr {$input($d,waveform) eq {Rectangular pulse (formal)}}]
        set oscillating [expr {$input($d,waveform) in {{Damped sine} {Damped cosine}}}]
        foreach {field enabled} [list duration_s $pulse sigma [expr {!$pulse}] omega [expr {!$pulse}] \
                damping_per_s [expr {!$pulse && $input($d,waveform) ne {Step}}] angular_frequency_rad_per_s $oscillating] {
            if {$enabled} {
                grid $d.inputs.$field
                grid $d.inputs.${field}Label
            } else {
                grid remove $d.inputs.$field $d.inputs.${field}Label
            }
        }
        $d.buttons.review configure -text [expr {$pulse ? {Review expression} : {Evaluate transform}}]
        $d.buttons.publish configure -text [expr {$pulse ? {Store Function} : {Publish Graph}}]
        $d.inputs.titleLabel configure -text [expr {$pulse ? {Function title} : {Graph title}}]
        $d.note configure -text [expr {$pulse ? {The pulse has the specified amplitude from 0 to T seconds and is zero elsewhere. Store the formal transform to inspect its typeset expression in the Function Viewer.} : {Enter imaginary coordinates separated by spaces. The convergence domain is strict for a nonzero waveform.}}]
    }
    set legendre [expr {[dict get $states($d) kind] eq {legendre}}]
    if {$legendre} {legendreControls $d $busy}
    set selected [expr {$selfContained || $legendre || $laplace || [dict get $states($d) kind] eq {variational_formal} || ([dict get $states($d) kind] in {fourier variational} ?
        ($input($d,dataset) ne {} && $input($d,x_variable_id) ne {} && $input($d,y_variable_id) ne {}) : $trig || [dict get $states($d) kind] eq {rlc} || [selectedProvider $d] ne {})}]
    if {[winfo exists $d.inputs.second_fit]} {
        set mode $input($d,fit_mode)
        set captions {roots {Find candidates} extrema {Find candidates} intersections {Find candidates}
            integral {Estimate integral} shape {Study shape}}
        $d.buttons.review configure -text [dict get $captions $mode]
        if {$mode eq {shape}} {
            grid $d.inputs.shape_metric
        } else {
            grid remove $d.inputs.shape_metric
        }
        if {$input($d,fit_mode) eq {intersections}} {
            grid $d.inputs.second_fit $d.inputs.second_fitLabel
            set selected [expr {$selected && $input($d,second_fit) ne {} && $input($d,second_fit) ne $input($d,dataset)}]
        } else {
            grid remove $d.inputs.second_fit $d.inputs.second_fitLabel
        }
    }
    if {[winfo exists $d.buttons.bounded]} {
        variable discoveryCache
        set path [list [cacheKey $d] entries $input($d,dataset) bounded_extrema]
        set allowed [expr {$selected && [dict exists $discoveryCache {*}$path] && [dict get $discoveryCache {*}$path]}]
        $d.buttons.bounded configure -state [expr {!$busy && $allowed ? {normal} : {disabled}}]
    }
    $d.buttons.review configure -state [expr {$busy || !$selected ? {disabled} : {normal}}]
    if {[winfo exists $d.buttons.publish]} {
        $d.buttons.publish configure -state [expr {$busy || [dict get $states($d) revision] eq {} ? {disabled} : {normal}}]
    }
    $d.buttons.cancel configure -state [expr {$busy ? {normal} : {disabled}}]
    if {[dict get $states($d) kind] eq {surface} && [winfo exists $d.partials]} {
        set available [expr {!$busy && [dict get $states($d) revision] ne {} && [selectedProvider $d] eq {function.physical_surface_v1} && $input($d,style) in {surface mesh contour3} && [llength [$d.partials.x cget -values]] >= 2 && [llength [$d.partials.y cget -values]] >= 2}]
        $d.partials.extrema configure -state [expr {$available ? {normal} : {disabled}}]
        foreach field {x y boundary} {$d.partials.$field configure -state [expr {$available ? {readonly} : {disabled}}]}
        $d.partials.run configure -state [expr {$available && [$d.partials.x current] >= 0 && [$d.partials.y current] >= 0 ? {normal} : {disabled}}]
    }
    set fields [dict get $states($d) editable]
    if {[winfo exists $d.buttons.publish]} {lappend fields title output_id}
    if {[dict get $states($d) kind] eq {surface}} {
        lappend fields style contour_levels
        if {$input($d,style) eq {contour3}} {grid $d.inputs.contour_levels $d.inputs.contour_levelsLabel} else {grid remove $d.inputs.contour_levels $d.inputs.contour_levelsLabel}
    }
    if {[dict get $states($d) kind] eq {rlc} && [dict get $states($d) topology] eq {continuous_tf}} {
        set note [dict get $states($d) transferNote]
        switch -- $input($d,composition) {
            {Response quotient (A / B)} {
                append note { A is the dividend and B is the divisor. Both responses must be defined and B must be nonzero.}
            }
            {Ideal parallel sum (A + B)} - {Ideal parallel difference (A − B)} {
                append note { Ideal parallel paths share one input and compatible outputs without mutual loading. Difference is A − B.}
            }
        }
        $d.note configure -text $note
        foreach key {second_numerator second_denominator} {
            if {$input($d,composition) ne {Single stage (A)}} {grid $d.inputs.$key $d.inputs.${key}Label} else {grid remove $d.inputs.$key $d.inputs.${key}Label}
        }
    }
    foreach k $fields {
        $d.inputs.$k configure -state [expr {$busy ? {disabled} : ($k in {composition model_kind waveform path_kind dataset second_fit style frequency_unit fit_mode mode angle_unit x_variable_id y_variable_id} ? {readonly} : {normal})}]
    }
    if {$trig} {
        variable trigModes
        set mode [dict get $trigModes $input($d,mode)]
        if {[lindex $mode 0] eq {angle}} {
            pack $d.buttons.circle $d.buttons.periodic -side left -padx {0 4}
            $d.buttons.periodic configure -state [expr {$busy || [dict get $states($d) circleResult] eq {} ? {disabled} : {normal}}]
        } else {
            pack forget $d.buttons.circle $d.buttons.periodic
            if {[winfo exists $d.periodic]} {destroy $d.periodic}
            if {[winfo exists $d.circle]} {destroy $d.circle}
        }
        set labels [lrange $mode 1 end]
        foreach field {first second third} label $labels {
            if {$label eq {}} {
                grid remove $d.inputs.$field $d.inputs.${field}Label
            } else {
                $d.inputs.${field}Label configure -text $label
                grid $d.inputs.$field
                grid $d.inputs.${field}Label
            }
        }
        if {[lindex [dict get $trigModes $input($d,mode)] 0] in {angle inverse}} {
            grid remove $d.inputs.length_unit $d.inputs.length_unitLabel
        } else {
            grid $d.inputs.length_unit
            grid $d.inputs.length_unitLabel
        }
    }
}
proc ::GX::PiecewiseStudy::closed {d actual} {
    variable states
    variable input
    variable lateCancel
    if {$d ne $actual || ![info exists states($d)]} return
    foreach {field command} {catalog datasetCatalogUnsubscribe listener scriptJobUnsubscribe} {
        set id [dict get $states($d) $field]
        if {$id ne {}} {catch {::GX::$command $id}}
    }
    set ticket [dict get $states($d) active]
    if {[dict exists $ticket cancelCommand] && [dict get $ticket job] eq {} && [dict get $ticket cancelled]} {
        set lateCancel([dict get $states($d) token]) [dict get $ticket cancelCommand]
    }
    if {[dict exists $ticket sourceRecheck]} {
        catch {::GX::scriptJobRequestCancel [dict get $ticket sourceRecheck]}
    }
    # A Session-scoped cache is shared while any Study dialog remains open.
    # Drop it when the last subscriber closes so changes while no dialog is
    # listening can never make a later opening reuse stale capability hints.
    set cacheKey [cacheKey $d]
    unset states($d)
    set stillOpen 0
    foreach other [array names states] {
        if {[cacheKey $other] eq $cacheKey} {set stillOpen 1;break}
    }
    if {!$stillOpen} {
        variable discoveryCache
        if {[dict exists $discoveryCache $cacheKey]} {dict unset discoveryCache $cacheKey}
    }
    array unset input "$d,*"
}
proc ::GX::PiecewiseStudy::current {d token} {
    variable states
    return [expr {[info exists states($d)] && [dict get $states($d) token] == $token &&
        ![catch {::GX::MathematicsExplorer::sessionToken} now] && [dict get $states($d) scope] eq $now}]
}

# Reject integral decimal spellings that binary64 would round in parallel input.
proc ::GX::PiecewiseStudy::parallelExactInteger {word value label} {
    if {![regexp {^([+-]?)(?:(\d+)(?:\.(\d*))?|\.(\d+))(?:[eE]([+-]?\d+))?$} $word -> sign whole fraction fractionalOnly exponent]} {error "$label must be a decimal number (for example, -1.5 or 2e3)."}
    if {$whole eq {}} {set whole 0; set fraction $fractionalOnly}
    if {$exponent eq {}} {set exponent 0}
    # Finite numeric validation has already run. Bound exponent parsing and avoid
    # constructing huge powers when zero or a fractional decimal needs no check.
    set digits [string trimleft "$whole$fraction" 0]
    if {$digits eq {}} {return}
    if {$value == 0} {error "$label is too small to represent as binary64. Enter a nonzero representable value or zero."}
    set exponentSign [expr {[string index $exponent 0] eq "-" ? -1 : 1}]
    set exponentDigits [string trimleft [string trimleft $exponent +-] 0]
    if {$exponentDigits eq {}} {set exponentDigits 0}
    if {[string length $exponentDigits] > 6} {return}
    set exponent 0
    foreach digit [split $exponentDigits {}] {set exponent [expr {$exponent * 10 + $digit}]}
    set exponent [expr {$exponentSign * $exponent}]
    set shift [expr {$exponent - [string length $fraction]}]
    if {$shift < 0} {
        set need [expr {-$shift}]
        if {$need > [string length $digits]} {return}
        if {[string trim [string range $digits end-[expr {$need-1}] end] 0] ne {}} {return}
        set digits [string range $digits 0 end-$need]
        if {$digits eq {}} {return}
        set shift 0
    }
    if {$shift > 400} {return}
    set exact 0
    foreach digit [split $digits {}] {set exact [expr {$exact * 10 + $digit}]}
    for {set i 0} {$i < $shift} {incr i} {set exact [expr {$exact * 10}]}
    if {$sign eq {-}} {set exact [expr {-$exact}]}
    if {[expr {entier($value)}] != $exact} {
        error "$label must be exactly representable as binary64 when it is an integer. Enter an exactly representable integer."
    }
}

# Parse parallel decimal lexemes as decimal, never Tcl octal or hexadecimal.
proc ::GX::PiecewiseStudy::parallelNumber {word label} {
    if {![regexp {^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$} $word]} {
        error "$label must be a decimal number (for example, -1.5 or 2e3)."
    }
    set normalized $word
    if {![regexp {[.eE]} $normalized]} {append normalized .0}
    set value [::GX::MathematicsExplorer::finiteNumber $normalized $label]
    parallelExactInteger $word $value $label
    return $value
}

# Both transfer factors use identical coefficient and properness checks.
proc ::GX::PiecewiseStudy::rationalStage {d prefix labelPrefix {exactParallel 0}} {
    variable input
    set stage {};set degrees {}
    foreach {key label} {numerator Numerator denominator Denominator} {
        set fullLabel "$labelPrefix$label"
        set words [regexp -all -inline {\S+} $input($d,${prefix}$key)]
        if {[llength $words] < 1 || [llength $words] > 3} {error "$fullLabel must have 1 to 3 coefficients in descending powers of s."}
        set values {};set degree -1;set i 0
        foreach word $words {
            if {$exactParallel} {
                set value [parallelNumber $word "$fullLabel coefficient [expr {$i + 1}]"]
            } else {
                set value [::GX::MathematicsExplorer::finiteNumber $word "$fullLabel coefficient"]
            }
            if {$key eq {denominator} && $i == 0 && $value == 0} {error "The leading [string tolower $fullLabel] coefficient must be nonzero."}
            if {$degree < 0 && $value != 0} {set degree [expr {[llength $words] - $i - 1}]}
            if {$exactParallel} {lappend values [list text $word]} else {lappend values [list real $value]}
            incr i
        }
        dict set degrees $key $degree
        dict set stage $key [list array $values]
    }
    if {[dict get $degrees numerator] > [dict get $degrees denominator]} {error "${labelPrefix}Numerator order must not exceed denominator order."}
    return $stage
}

proc ::GX::PiecewiseStudy::rlcInputs {d} {
    variable input
    variable states
    set fields [dict create frequency_unit [list text $input($d,frequency_unit)]]
    if {[dict get $states($d) topology] eq {continuous_tf}} {
        set mode $input($d,composition)
        set exactCoefficients [expr {$mode in {{Ideal parallel sum (A + B)} {Ideal parallel difference (A − B)} {Response quotient (A / B)}}}]
        set stageALabel [expr {$exactCoefficients ? {Stage A } : {}}]
        set fields [dict merge $fields [rationalStage $d {} $stageALabel $exactCoefficients]]
        if {$mode ne {Single stage (A)}} {
            if {$mode ne {Cascade (A then B)} && !$exactCoefficients} {error {Choose a supported transfer combination.}}
            dict set fields second_stage [list object [rationalStage $d second_ {Stage B } $exactCoefficients]]
            if {$mode eq {Response quotient (A / B)}} {dict set fields composition [list text response_quotient]}
            if {$mode eq {Ideal parallel sum (A + B)}} {dict set fields composition [list text parallel_sum]}
            if {$mode eq {Ideal parallel difference (A − B)}} {dict set fields composition [list text parallel_difference]}
        }
    } else {
        foreach {key label} {resistance_ohm Resistance inductance_h Inductance capacitance_f Capacitance} {
            set value [::GX::MathematicsExplorer::finiteNumber $input($d,$key) $label]
            if {$value <= 0} {error "$label must be positive."}
            dict set fields $key [list real $value]
        }
    }
    set frequencies [regexp -all -inline {\S+} $input($d,frequencies)]
    if {[llength $frequencies] < 2 || [llength $frequencies] > 512} {error {Enter 2 to 512 increasing frequency samples.}}
    set previous 0
    set samples {}
    foreach item $frequencies {
        set value [::GX::MathematicsExplorer::finiteNumber $item Frequency]
        if {$value <= $previous} {error {Frequencies must be positive and strictly increasing.}}
        lappend samples [list real $value]
        set previous $value
    }
    dict set fields frequencies [list array $samples]
    return $fields
}

proc ::GX::PiecewiseStudy::functionDialog {d} {
    variable states
    variable input
    if {![dict exists $states($d) publishedFit] || [dict get $states($d) active] ne {}} return
    set fit [dict get $states($d) publishedFit]
    set panel $d.function
    if {[winfo exists $panel]} {raise $panel;return}
    toplevel $panel
    wm title $panel {Store Fourier Function}
    wm transient $panel $d
    ttk::frame $panel.body -padding 12
    pack $panel.body -fill both -expand 1
    grid columnconfigure $panel.body 1 -weight 1
    ttk::label $panel.body.source -text "Published reconstruction: [dict get $fit dataset]"
    grid $panel.body.source -row 0 -column 0 -columnspan 2 -sticky w -pady 5
    set input($d,functionOrder) [dict get $fit retained]
    set input($d,functionId) "[string range [dict get $fit dataset] 0 80]_function"
    set input($d,functionTitle) [dict get $fit title]
    foreach {key label row} {functionOrder {Retained harmonics} 1 functionId {New Function Dataset ID} 2 functionTitle {Function title} 3} {
        ttk::label $panel.body.${key}Label -text $label
        if {$key eq {functionOrder}} {
            set orders {}
            for {set n 0} {$n <= [dict get $fit order]} {incr n} {lappend orders $n}
            ttk::combobox $panel.body.$key -state readonly -values $orders -textvariable ::GX::PiecewiseStudy::input($d,$key)
        } else {
            ttk::entry $panel.body.$key -textvariable ::GX::PiecewiseStudy::input($d,$key)
        }
        grid $panel.body.${key}Label -row $row -column 0 -sticky w -padx {0 8} -pady 3
        grid $panel.body.$key -row $row -column 1 -sticky ew -pady 3
    }
    ttk::button $panel.body.save -text {Store Function} -command [list ::GX::PiecewiseStudy::submit $d store_function]
    ttk::button $panel.body.cancel -text Cancel -command [list destroy $panel]
    grid $panel.body.cancel -row 4 -column 0 -sticky e -pady 6
    grid $panel.body.save -row 4 -column 1 -sticky e -pady 6
    bind $panel <Escape> [list destroy $panel]
    focus $panel.body.functionOrder
}

proc ::GX::PiecewiseStudy::korenParameterDialog {d} {
    variable input
    set panel $d.korenParameterDialog
    if {[winfo exists $panel]} {raise $panel; focus $panel.vak; return}
    toplevel $panel
    wm title $panel {Koren fixed-electrode parameter study}
    wm transient $panel $d
    foreach {key label initial} {vak {Plate-to-cathode vak (V)} 100 vgk {Grid-to-cathode vgk (V)} -5 parameter {Sweep parameter} mu values {Sweep values (ordered)} {}} {
        set input($d,koren_$key) $initial
        ttk::label $panel.${key}Label -text $label
        if {$key eq {parameter}} {
            ttk::combobox $panel.$key -state readonly -width 24 -values {mu Kp Kvb Kg1 Ex} -textvariable ::GX::PiecewiseStudy::input($d,koren_$key)
        } else {ttk::entry $panel.$key -width 24 -textvariable ::GX::PiecewiseStudy::input($d,koren_$key)}
        pack $panel.${key}Label -anchor w -padx 10
        pack $panel.$key -fill x -padx 10 -pady {0 3}
    }
    ttk::label $panel.note -wraplength 390 -text {Electrode voltages stay fixed. Sensitivities are mA per unit increment of the original normalized descriptor coefficient; elasticities are dimensionless. Sweep values use the selected descriptor coefficient convention. This is not a refit or uncertainty estimate.}
    pack $panel.note -fill x -padx 10 -pady 5
    ttk::label $panel.status -text {} -wraplength 390
    pack $panel.status -fill x -padx 10
    ttk::frame $panel.buttons
    ttk::button $panel.buttons.local -text {Local sensitivities} -command [list ::GX::PiecewiseStudy::submitKorenParameters $d koren_local]
    ttk::button $panel.buttons.sweep -text {Sweep parameter} -command [list ::GX::PiecewiseStudy::submitKorenParameters $d koren_sweep]
    ttk::button $panel.buttons.close -text Close -command [list destroy $panel]
    pack $panel.buttons.local $panel.buttons.sweep $panel.buttons.close -side left -padx 3
    pack $panel.buttons -anchor w -padx 7 -pady 5
    bind $panel <Escape> [list destroy $panel]
    focus $panel.vak
}

proc ::GX::PiecewiseStudy::submitKorenParameters {d action} {
    variable states
    submit $d $action
    if {[info exists states($d)] && [dict get $states($d) active] ne {}} {
        destroy $d.korenParameterDialog
    } elseif {[winfo exists $d.korenParameterDialog.status]} {
        $d.korenParameterDialog.status configure -text [$d.status cget -text]
    }
}

proc ::GX::PiecewiseStudy::submit {d action} {
    variable registrar
    variable states
    variable input
    variable serial
    set s $states($d)
    set token [dict get $s token]
    if {![current $d $token] || [dict get $s active] ne {}} return
    if {[catch {
        set kind [dict get $s kind]
        set dataset {}
        set nonce [incr serial]
        set f [dict create action [list text $action] request_id [list text $nonce]]
        set client $kind
        if {$action eq {store_function}} {
            if {$kind ne {fourier} || ![dict exists $s publishedFit]} {error {Publish the Fourier reconstruction first.}}
            set fit [dict get $s publishedFit]
            set dataset [dict get $fit dataset]
            set id $input($d,functionId)
            set title [string trim $input($d,functionTitle)]
            set order $input($d,functionOrder)
            if {![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,99}$} $id] || $id in [list $dataset $input($d,dataset)]} {
                error {Choose a new Function Dataset ID distinct from its source and reconstruction.}
            }
            if {$title eq {} || [string length $title]>256} {error {Enter a Function title of 1 to 256 characters.}}
            if {![string is integer -strict $order] || $order<0 || $order>[dict get $fit order]} {error {Choose a retained harmonic order within the fit.}}
            dict set f job_id [list text [dict get $fit job]]
            dict set f output_dataset_id [list text $dataset]
            dict set f function_id [list text $id]
            dict set f retained_order [list int $order]
            dict set f title [list text $title]
            set client fourier_function
            destroy $d.function
        } elseif {$kind eq {trigonometry}} {
            if {$action eq {periodic}} {
                if {[dict get $s circleResult] eq {} || [dict get $s revision] eq {}} {error {Calculate the current angles first.}}
                dict set f source_revision [list text [dict get $s revision]]
            } elseif {$action eq {review}} {
                dict set states($d) circleResult {}
                dict set states($d) periodicSeries {}
                drawCircle $d
                drawPeriodic $d
                ::GX::FunctionViewer::setText $d.result.text {}
            } else {error {Unknown trigonometry action.}}
            variable trigModes
            set spec [dict get $trigModes $input($d,mode)]
            set mode [lindex $spec 0]
            dict set f mode [list text $mode]
            dict set f angle_unit [list text $input($d,angle_unit)]
            foreach field {first second third} label [lrange $spec 1 end] {
                if {$label ne {}} {dict set f $field [list real [::GX::MathematicsExplorer::finiteNumber $input($d,$field) $label]]}
            }
            if {$mode ni {angle inverse}} {dict set f length_unit [list text [string trim $input($d,length_unit)]]}
        } elseif {$kind eq {laplace} && $input($d,waveform) eq {Rectangular pulse (formal)}} {
            set client laplace_pulse
            foreach field {amplitude duration_s} {
                set value [::GX::MathematicsExplorer::finiteNumber $input($d,$field) [$d.inputs.${field}Label cget -text]]
                if {$field eq {duration_s} && $value <= 0} {error {Pulse duration must be greater than zero.}}
                dict set f $field [list real $value]
            }
            set title [string trim $input($d,title)]
            if {$title eq {} || [string length $title]>256} {error {Enter a Function title of 1 to 256 characters.}}
            dict set f title [list text $title]
            dict set f signal_unit [list text [string trim $input($d,signal_unit)]]
            if {$action eq {review}} {::GX::FunctionViewer::setText $d.result.text {}}
        } elseif {$kind eq {laplace}} {
            set waveform [dict get {Step step Exponential exponential {Damped sine} sine {Damped cosine} cosine} $input($d,waveform)]
            dict set f waveform [list text $waveform]
            dict set f signal_unit [list text [string trim $input($d,signal_unit)]]
            set parameters {amplitude sigma}
            if {$waveform ne {step}} {lappend parameters damping_per_s}
            if {$waveform in {sine cosine}} {lappend parameters angular_frequency_rad_per_s}
            foreach field $parameters {
                dict set f $field [list real [::GX::MathematicsExplorer::finiteNumber $input($d,$field) [$d.inputs.${field}Label cget -text]]]
            }
            set words [regexp -all -inline {\S+} [string trim $input($d,omega)]]
            if {![llength $words] || [llength $words]>1024} {error {Enter 1–1024 imaginary coordinates separated by spaces.}}
            set samples {}
            foreach word $words {lappend samples [list real [::GX::MathematicsExplorer::finiteNumber $word {Imaginary coordinate}]]}
            dict set f omega [list array $samples]
            if {$action eq {review}} {::GX::FunctionViewer::setText $d.result.text {}}
        } elseif {$kind eq {variational_formal}} {
            set model [dict get {{Lagrangian L(q,v)} lagrangian {Hamiltonian H(q,p)} hamiltonian} $input($d,model_kind)]
            dict set f model_kind [list text $model]
            set coordinate [string trim $input($d,coordinate)]
            set reserved [expr {$model eq {lagrangian} ? {m k v L} : {m k p H}}]
            if {![regexp {^[A-Za-z][A-Za-z0-9_]{0,31}$} $coordinate] || $coordinate in $reserved} {error {Choose a distinct coordinate label of 1–32 ASCII letters, digits or underscores, starting with a letter.}}
            dict set f coordinate [list text $coordinate]
            foreach field {mass stiffness} {
                set value [string trim $input($d,$field)]
                ::GX::MathematicsExplorer::finiteNumber $value [$d.inputs.${field}Label cget -text]
                if {$field eq {mass} && $value <= 0} {error {Mass must be positive.}}
                dict set f $field [list text $value]
            }
            dict set f title [list text [string trim $input($d,title)]]
            if {$action eq {review}} {::GX::FunctionViewer::setText $d.result.text {}}
        } elseif {$kind eq {legendre}} {
            set f [dict merge $f [legendreInputs $d]]
            if {$action eq {review}} {::GX::FunctionViewer::setText $d.result.text {}}
        } elseif {$kind eq {variational}} {
            if {$input($d,path_kind) eq {Dataset trajectory}} {
                set dataset $input($d,dataset)
                dict set f path {text dataset}
                dict set f dataset_id [list text $dataset]
                foreach field {x_variable_id y_variable_id} {dict set f $field [list text $input($d,$field)]}
            } elseif {$input($d,path_kind) eq {Fixed-endpoint free particle}} {
                dict set f path {text fixed_endpoints}
                foreach field {initial_position final_position duration} {
                    set value [::GX::MathematicsExplorer::finiteNumber $input($d,$field) [$d.inputs.${field}Label cget -text]]
                    if {$field eq {duration} && $value <= 0} {error {Duration must be positive.}}
                    dict set f $field [list real $value]
                }
                set count [string trim $input($d,interval_count)]
                if {![string is integer -strict $count] || $count < 2 || $count > 511} {error {Choose 2–511 velocity intervals.}}
                dict set f interval_count [list int [expr {int($count)}]]
                set knot [string trim $input($d,waypoint_index)]
                set position [string trim $input($d,waypoint_position)]
                if {$knot ne {} || $position ne {}} {
                    if {![string is integer -strict $knot] || $knot <= 0 || $knot >= $count || $position eq {}} {
                        error {Enter both an interior knot index and its position in metres, or leave both fields empty.}
                    }
                    dict set f waypoint_index [list int [expr {int($knot)}]]
                    dict set f waypoint_position [list real [::GX::MathematicsExplorer::finiteNumber $position {Interior position}]]
                }
            } elseif {$input($d,path_kind) eq {Solve initial-value problem}} {
                dict set f path {text solved}
                foreach field {initial_position initial_velocity duration} {
                    set value [::GX::MathematicsExplorer::finiteNumber $input($d,$field) [$d.inputs.${field}Label cget -text]]
                    if {$field eq {duration} && $value <= 0} {error {Duration must be positive.}}
                    dict set f $field [list real $value]
                }
                set count $input($d,sample_count)
                if {![string is integer -strict $count] || $count < 3 || $count > 512} {error {Choose 3–512 output samples.}}
                dict set f sample_count [list int [expr {int($count)}]]
            } else {dict set f path {text reference}}
            foreach {field label} {mass Mass stiffness Stiffness} {
                if {$field eq {stiffness} && $input($d,path_kind) eq {Fixed-endpoint free particle}} continue
                set value [::GX::MathematicsExplorer::finiteNumber $input($d,$field) $label]
                if {$field eq {mass} && $value <= 0} {error {Mass must be positive.}}
                dict set f $field [list real $value]
            }
            if {$action eq {review}} {::GX::FunctionViewer::setText $d.result.text {}}
        } elseif {$kind eq {fourier}} {
            set dataset $input($d,dataset)
            dict set f dataset_id [list text $dataset]
            foreach key {x_variable_id y_variable_id} {dict set f $key [list text $input($d,$key)]}
            set period [::GX::MathematicsExplorer::finiteNumber $input($d,period) Period]
            if {$period<=0} {error {Enter a positive period in the selected time variable's unit.}}
            dict set f period [list real $period]
            set fit $input($d,fit_order)
            if {![string is integer -strict $fit] || $fit<1 || $fit>32} {error {Choose a fitted order between 1 and 32.}}
            dict set f fit_order [list int [expr {int($fit)}]]
            set orders {}
            set encoded {}
            foreach word [regexp -all -inline {\S+} $input($d,retained_order)] {
                if {![string is integer -strict $word] || $word<0 || $word>$fit} {
                    error {Each retained order must be an integer from zero through the fitted order.}
                }
                set n [expr {int($word)}]
                if {$n in $orders} {error {Enter each retained order only once.}}
                lappend orders $n
                lappend encoded [list int $n]
            }
            if {![llength $orders]} {error {Enter at least one retained order.}}
            dict set f retained_order [list int [lindex $orders 0]]
            if {[llength $orders]>1} {dict set f retained_orders [list array $encoded]}
            if {$action eq {review}} {::GX::FunctionViewer::setText $d.result.text {}}
        } elseif {$kind eq {rlc}} {
            set f [dict merge $f [rlcInputs $d]]
            dict set f topology [list text [dict get $s topology]]
        } else {
            set dataset $input($d,dataset)
            set selectedProvider [selectedProvider $d]
            if {$selectedProvider eq {}} {error {Choose a compatible Function Dataset.}}
            dict set f dataset [list text $dataset]
        }
        if {$kind eq {accepted_fit}} {
            variable discoveryCache
            set sourceRevision [dict get $discoveryCache [cacheKey $d] entries $dataset revision]
            set lower [::GX::MathematicsExplorer::finiteNumber $input($d,lower) {Lower bound}]
            set upper [::GX::MathematicsExplorer::finiteNumber $input($d,upper) {Upper bound}]
            set unit [string trim $input($d,fit_unit)]
            if {$lower >= $upper || $unit eq {}} {error {Enter increasing bounds and the original predictor Unit.}}
            set study [dict create minimum [list real $lower] maximum [list real $upper] coordinate_unit [list text $unit]]
            if {$input($d,fit_mode) eq {intersections}} {
                set second $input($d,second_fit)
                set choices [dict get $discoveryCache [cacheKey $d] entries]
                if {$second eq $dataset || ![dict exists $choices $second revision] ||
                    $second ni [dict get $states($d) candidates] ||
                    [dict get $choices $second provider_id] ne {function.accepted_polynomial_v1} ||
                    ![dict get $choices $second sampleable]} {error {Choose a distinct eligible fitted Function.}}
                set secondRevision [dict get $choices $second revision]
                dict set study expected_left_revision [list text $sourceRevision]
                dict set study expected_right_revision [list text $secondRevision]
                dict set f second [list text $second]
            } else {
                dict set study mode [list text $input($d,fit_mode)]
                dict set study expected_dataset_revision [list text $sourceRevision]
                if {$input($d,fit_mode) eq {shape} && $input($d,shape_metric)} {
                    dict set study metric [list text equal_scale_euclidean]
                }
            }
            dict set f study [list object $study]
        }
        if {$kind eq {surface}} {
            dict set f provider_id [list text $selectedProvider]
            if {$action ni {koren_local koren_sweep}} {
                foreach axis {x y} {
                    set value [string trim $input($d,$axis)]
                    if {$value eq {}} {error "Enter the [string toupper $axis] grid coordinates."}
                    dict set f $axis [list text $value]
                }
            }
            dict set f style [list text $input($d,style)]
            if {$input($d,style) eq {contour3} && $action eq {publish}} {
                set levels [string trim $input($d,contour_levels)]
                if {![regexp {^[0-9]+$} $levels]} {error {Enter a whole contour level count from 2 to 512.}}
                set levels [string trimleft $levels 0]
                if {$levels eq {}} {set levels 0}
                if {[string length $levels] > 3 || $levels < 2 || $levels > 512} {error {Enter a whole contour level count from 2 to 512.}}
                dict set f contour_levels [list int $levels]
            }
            if {$action in {koren_local koren_sweep}} {
                if {$selectedProvider ne {function.koren_static_6bx7_v1}} {error {Choose a Koren static Function.}}
                dict set states($d) revision {}
                foreach key {vak vgk} {
                    set value [::GX::MathematicsExplorer::finiteNumber $input($d,koren_$key) "Electrode $key"]
                    dict set f $key [list real $value]
                }
                if {$action eq {koren_sweep}} {
                    set values [regexp -all -inline {\S+} $input($d,koren_values)]
                    if {[llength $values] < 1 || [llength $values] > 128} {error {Enter 1 to 128 ordered parameter values.}}
                    set encoded {}
                    foreach value $values {lappend encoded [list real [::GX::MathematicsExplorer::finiteNumber $value {Sweep value}]]}
                    dict set f parameter_id [list text $input($d,koren_parameter)]
                    dict set f values [list array $encoded]
                }
            }
            if {$action eq {extrema}} {
                if {[dict get $s revision] eq {} || $selectedProvider ne {function.physical_surface_v1} || $input($d,style) ni {surface mesh contour3} || ![dict exists $s surfaceReviewSummary]} {error {Review a rectangular physical surface grid before finding extrema.}}
                dict set f source_revision [list text [dict get $s revision]]
                set client surface_extrema
            }
            if {$action eq {partials}} {
                if {[dict get $s revision] eq {} || $selectedProvider ne {function.physical_surface_v1} || $input($d,style) ni {surface mesh contour3}} {error {Review a rectangular physical surface grid before evaluating partials.}}
                set xi [$d.partials.x current]; set yi [$d.partials.y current]
                if {$xi < 0 || $yi < 0} {error {Choose an X and Y coordinate from the reviewed grid.}}
                dict set f x_index [list int $xi]
                dict set f y_index [list int $yi]
                dict set f boundary [list text [dict get {{One-sided} one_sided Unavailable nan} [$d.partials.boundary get]]]
                dict set f source_revision [list text [dict get $s revision]]
                set client surface_partials
            }
        } elseif {$kind eq {piecewise}} {
            if {$action eq {bounded_extrema}} {
                variable discoveryCache
                set entry [dict get $discoveryCache [cacheKey $d] entries $dataset]
                if {![dict exists $entry bounded_extrema] || ![dict get $entry bounded_extrema]} {
                    error {The selected Function has no declared extrema capability.}
                }
                set sourceRevision [dict get $entry revision]
                dict set f expected_dataset_revision [list text $sourceRevision]
            } else {
                set n $input($d,samples)
                if {![string is integer -strict $n] || $n<1 || $n>4096} {error {Enter a sample allowance from 1 to 4096.}}
                dict set f samples [list int $n]
            }
            if {$input($d,lower) ne {} || $input($d,upper) ne {}} {
                foreach bound {lower upper} {
                    set value [::GX::MathematicsExplorer::finiteNumber $input($d,$bound) "Window $bound bound"]
                    dict set limits $bound [list real $value]
                }
                if {$input($d,lower)>$input($d,upper)} {error {The window start must be at or below its end.}}
                if {$action eq {bounded_extrema}} {
                    dict set limits lower_closed [list bool $input($d,extremaLowerClosed)]
                    dict set limits upper_closed [list bool $input($d,extremaUpperClosed)]
                }
                dict set f window [list object $limits]
            }
        }
        if {$action eq {publish}} {
            if {[dict get $s revision] eq {}} {error {Review the current Study before publishing.}}
            if {![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,99}$} $input($d,output_id)]} {error {Enter a new Dataset ID of up to 100 characters, starting with a letter.}}
            if {[string trim $input($d,title)] eq {} || [string length $input($d,title)]>256} {error "Enter a title of 1 to 256 characters."}
            dict set f output_id [list text $input($d,output_id)]
            if {$client ne {laplace_pulse}} {dict set f title [list text $input($d,title)]}
            dict set f source_revision [list text [dict get $s revision]]
        } elseif {$action eq {review}} {
            dict set states($d) revision {}
            if {$kind eq {surface}} {
                dict unset states($d) surfaceReviewSummary
                foreach axis {x y} {$d.partials.$axis configure -values {}; $d.partials.$axis set {}}
                ::GX::FunctionViewer::setText $d.result.text {}
            }
        }
        if {$action in {partials extrema}} {::GX::FunctionViewer::setText $d.result.text [dict get $s surfaceReviewSummary]}
        if {$action in {koren_local koren_sweep}} {::GX::FunctionViewer::setText $d.result.text {}}
        set request [binary encode base64 -maxlen 0 [encoding convertto utf-8 [::GX::nativeWorkspaceJsonEncode [list object $f]]]]
        set gen [::GX::datasetPublicationV2DictDefault $s generation 0]
        dict set states($d) active [dict create action $action client $client nonce $nonce dataset $dataset generation $gen request $request cancelled 0 job {}]
        if {$kind eq {accepted_fit} || $action eq {bounded_extrema}} {
            dict set states($d) active sourceRevision $sourceRevision
            if {[info exists secondRevision]} {
                dict set states($d) active second $second
                dict set states($d) active secondRevision $secondRevision
            }
        }
        if {$action eq {partials}} {dict set states($d) active coordinates [list $xi $yi [$d.partials.boundary get]]}
        if {$kind eq {fourier} && $action eq {publish}} {
            dict set states($d) active fit [dict create dataset $input($d,output_id) title $input($d,title) \
                order $input($d,fit_order) retained [lindex $orders 0]]
        }
        controls $d
        $d.status configure -text {Preparing the registered Session Job…}
        set command [list {*}[auto_execok tclsh] $registrar $::GX::scriptDir [dict get $s session] [dict get $s device] [dict get $s inode] $client]
        ::GX::scriptJobAsync $command {} [list ::GX::PiecewiseStudy::registered $d $token] {timeout_ms 30000}
    } reason]} {finish $d $reason}
}

proc ::GX::PiecewiseStudy::registered {d token response} {
    variable states
    if {![current $d $token]} return
    if {[dict get $states($d) active cancelled]} {finish $d {Study cancelled before Job submission.};return}
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set reg [dict get $response result]
        set options [dict create session [dict get $states($d) session] expected_script [dict get $reg expected_script]]
        dict set states($d) registration $reg
        set args [dict create study_request [dict get $states($d) active request]]
        dict set states($d) active cancelCommand [::GX::scriptJobCommand cancel]
        set var ::GX::_scriptJobAdmissionWorkspaceAccess
        set existed [info exists $var]
        if {$existed} {set old [set $var]}
        set $var read_only
        try {
            ::GX::scriptJobSubmit [dict get $reg reference] $args $options [list ::GX::PiecewiseStudy::admitted $d $token]
        } finally {
            if {$existed} {set $var $old} else {unset $var}
        }
    } reason]} {finish $d $reason}
}

proc ::GX::PiecewiseStudy::admitted {d token response} {
    variable states
    variable lateCancel
    if {[info exists lateCancel($token)]} {
        set command $lateCancel($token)
        unset lateCancel($token)
        if {[dict get $response ok]} {
            ::GX::scriptJobAsync [list {*}$command [dict get $response result id]] {} {} {ui_lifetime 0}
        }
        return
    }
    if {![current $d $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set job [dict get $response result id]
        dict set states($d) active job $job
        set listener [::GX::_scriptJobSubscribeAdmitted $job [list ::GX::PiecewiseStudy::event $d $token]]
        dict set states($d) listener $listener
        $d.status configure -text "Study Job $job. Closing this window leaves the Job in Jobs."
        if {[dict get $states($d) active cancelled]} {cancel $d}
    } reason]} {finish $d $reason}
}
proc ::GX::PiecewiseStudy::cancel {d} {
    variable states
    set ticket [dict get $states($d) active]
    if {$ticket eq {}} return
    dict set states($d) active cancelled 1
    set job [dict get $ticket job]
    if {[dict exists $ticket sourceRecheck]} {
        ::GX::scriptJobRequestCancel [dict get $ticket sourceRecheck]
    } elseif {$job ne {}} {
        ::GX::scriptJobAsync [::GX::scriptJobCommand cancel $job] {} [list ::GX::PiecewiseStudy::cancelSent $d [dict get $states($d) token] $job]
    }
    $d.status configure -text {Cancellation requested. Waiting for the Job outcome.}
}
proc ::GX::PiecewiseStudy::cancelSent {d token job response} {
    variable states
    if {[current $d $token] && [dict exists $states($d) active job] && [dict get $states($d) active job] eq $job && ![dict get $response ok]} {
        $d.status configure -text [dict get $response error]
    }
}
proc ::GX::PiecewiseStudy::event {d token event} {
    variable states
    if {![current $d $token] || [dict get $states($d) active job] ne [dict get $event job_id]} return
    if {![dict get $event terminal]} {
        if {[dict exists $event state] && ![dict get $states($d) active cancelled]} {
            $d.status configure -text "Job [dict get $event job_id]: [dict get $event state]."
        }
        return
    }
    set job [dict get $event job_id]
    ::GX::scriptJobUnsubscribe [dict get $states($d) listener]
    dict set states($d) listener {}
    ::GX::scriptJobAsync [::GX::scriptJobCommand inspect $job] {} [list ::GX::PiecewiseStudy::inspected $d $token]
}
proc ::GX::PiecewiseStudy::inspected {d token response} {
    variable states
    variable input
    if {![current $d $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set r [dict get $response result]
        set job [dict get $states($d) active job]
        set reg [dict get $states($d) registration]
        if {[dict get $r id] ne $job || [dict get $r session] ne [dict get $states($d) session] ||
            [dict get $r reference] ne [dict get $reg reference] || [dict get $r snapshot_validation] ne {verified} ||
            [dict get $r source_sha256] ne [dict get $reg expected_script expected_sha256]} {error {The completed Job differs from the submitted Study client.}}
        set ids [dict get $r published_datasets]
        dict set states($d) active committed $ids
        dict set states($d) active terminalState [dict get $r state]
        ::GX::scriptJobAsync [::GX::scriptJobCommand log_read $job 0 262144 1] {} [list ::GX::PiecewiseStudy::logged $d $token] {max_bytes 524288}
    } reason]} {finish $d $reason}
}
proc ::GX::PiecewiseStudy::logged {d token response} {
    variable states
    if {![current $d $token]} return
    if {[catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set chunk [dict get $response result]
        set ticket [dict get $states($d) active]
        set kind [dict get $states($d) kind]
        set marker [dict get {accepted_fit GXTXT_ACCEPTED_POLYNOMIAL_STUDY surface GXTXT_SURFACE_STUDY piecewise GXTXT_PIECEWISE_STUDY rlc GXTXT_RLC_STUDY trigonometry GXTXT_TRIG_STUDY fourier GXTXT_FOURIER_STUDY variational GXTXT_VARIATIONAL_STUDY variational_formal GXTXT_VARIATIONAL_FORMAL legendre GXTXT_VARIATIONAL_STUDY laplace GXTXT_LAPLACE_STUDY} $kind]
        if {[dict get $ticket action] eq {store_function}} {set marker GXTXT_FOURIER_FUNCTION}
        if {[dict get $ticket terminalState] ne {COMPLETED}} {
            set message "Job [dict get $ticket job]: [dict get $ticket terminalState]."
            if {[llength [dict get $ticket committed]]} {append message " Committed Datasets: [join [dict get $ticket committed] {, }]."}
            if {[dict get $chunk available]} {
                set diagnostic [lindex [split [string trim [dict get $chunk content]] \n] end]
                if {![string match "$marker *" $diagnostic]} {append message "\n[string range $diagnostic 0 700]"}
            }
            error $message
        }
        if {![dict get $chunk available] || ![regexp -line [format {^%s ([A-Za-z0-9+/=]+)\r?$} $marker] [dict get $chunk content] -> raw]} {error {The registered Job has no readable Study report.}}
        set r [::GX::nativeWorkspaceDecode [::GX::nativeWorkspaceJsonDecode [encoding convertfrom utf-8 [binary decode base64 -strict $raw]]]]
        if {[dict get $ticket action] ne [dict get $r action] ||
            ($kind ni {rlc trigonometry} && [dict get $ticket dataset] ne [dict get $r dataset])} {error {The report belongs to a different Study request.}}
        if {[dict get $ticket nonce] ne [dict get $r request_id]} {error {The returned Study request identity changed.}}
        if {[dict get $r action] eq {store_function}} {
            set ids [dict get $r dataset_ids]
            if {[llength $ids]!=1 || $ids ne [dict get $ticket committed]} {
                error {The Function publication receipt differs from the Job record. Inspect the Job before retrying.}
            }
            set text "Function Dataset: [lindex $ids 0]\nRetained harmonics: [dict get $r retained_order]\nPublished reconstruction: [dict get $r dataset]"
            set message {Function stored. Open its Dataset to inspect the formula and fitted coefficients.}
        } elseif {[dict get $r action] eq {periodic}} {
            if {$kind ne {trigonometry} || [dict get $ticket cancelled] || ![winfo exists $d.periodic] ||
                [dict get $ticket generation] != [::GX::datasetPublicationV2DictDefault $states($d) generation 0] ||
                [dict get $states($d) revision] ne [dict get $r source_revision]} {
                error {The periodic curve request was cancelled or its angles changed.}
            }
            dict set states($d) periodicSeries [periodicResult [dict get $r curves] [dict get $states($d) circleResult]]
            drawPeriodic $d
            set message {Periodic curves ready.}
        } elseif {[dict get $r action] eq {extrema}} {
            if {$kind ne {surface} || [dict get $ticket cancelled] || [dict get $ticket generation] != [::GX::datasetPublicationV2DictDefault $states($d) generation 0] || [dict get $states($d) revision] eq {} || [dict get $r source_revision] ne [dict get $states($d) revision] || ![dict exists $states($d) surfaceReviewSummary]} {error {The grid or source changed. Review the current grid and find extrema again.}}
            set text "[dict get $states($d) surfaceReviewSummary]\n\nRectangle extrema (reviewed bounds):\n[dict get $r summary]"
            set message {Rectangle extrema evaluated for the reviewed bounds.}
        } elseif {[dict get $r action] eq {partials}} {
            if {$kind ne {surface} || [dict get $ticket cancelled] || [dict get $ticket generation] != [::GX::datasetPublicationV2DictDefault $states($d) generation 0] || [dict get $states($d) revision] eq {} || [dict get $r source_revision] ne [dict get $states($d) revision] || [dict get $ticket coordinates] ne [list [$d.partials.x current] [$d.partials.y current] [$d.partials.boundary get]]} {error {The grid or selected coordinates changed. Review the current grid and evaluate again.}}
            set text "[dict get $states($d) surfaceReviewSummary]\n\n[dict get $r summary]"
            set message {Sampled partial derivatives evaluated.}
        } elseif {[dict get $r action] in {koren_local koren_sweep}} {
            if {$kind ne {surface} || [dict get $ticket cancelled] || [dict get $ticket generation] != [::GX::datasetPublicationV2DictDefault $states($d) generation 0]} {error {The Function selection changed or the parameter study was cancelled.}}
            set text [dict get $r summary]
            set message {Parameter study complete. Review the grid again before publishing a Graph.}
        } elseif {($kind eq {accepted_fit} && [dict get $r action] eq {review}) ||
                  ($kind eq {piecewise} && [dict get $r action] eq {bounded_extrema})} {
            if {[dict get $ticket cancelled] || [dict get $ticket generation] != [::GX::datasetPublicationV2DictDefault $states($d) generation 0] ||
                [dict get $r source_revision] ne [dict get $ticket sourceRevision] || [llength [dict get $ticket committed]]} {
                error {The fitted Function changed or the study was cancelled. Run the current study again.}
            }
            if {[dict exists $ticket second] &&
                ([dict get $r second] ne [dict get $ticket second] || [dict get $r second_revision] ne [dict get $ticket secondRevision])} {
                error {The second fitted Function differs from the completed Job.}
            }
            verifyAcceptedFitSource $d $token $ticket [dict get $r summary]
            set awaitingSource 1
        } elseif {[dict get $r action] eq {review}} {
            if {$kind in {surface fourier variational variational_formal legendre laplace} && [dict get $ticket cancelled]} {
                error {Review cancelled. Review the current inputs again before publishing.}
            }
            if {[dict get $ticket generation] != [::GX::datasetPublicationV2DictDefault $states($d) generation 0]} {error {The selection changed during review. Review the current Function again.}}
            if {![regexp {^[0-9a-f]{64}$} [dict get $r source_revision]]} {error {The review has no verified source revision.}}
            set publishable 1
            if {$kind in {fourier legendre} || ($kind eq {rlc} && [dict get $states($d) topology] eq {continuous_tf})} {
                if {![dict exists $r publishable] || ![string is boolean -strict [dict get $r publishable]]} {
                    error {The scientific review did not state whether its result can be published.}
                }
                set publishable [dict get $r publishable]
            }
            if {$kind eq {trigonometry} && [dict get $r calculation mode] eq {angle}} {
                if {[dict get $ticket cancelled]} {error {Study cancelled. Choose Calculate to review these inputs.}}
                set circle [circleResult [dict get $r calculation]]
                dict set circle period [dict get $r calculation results period]
            }
            if {$publishable} {dict set states($d) revision [dict get $r source_revision]}
            set text [dict get $r summary]
            if {$kind eq {surface} && [dict get $r view] eq {grid} && [selectedProvider $d] eq {function.physical_surface_v1}} {
                dict set states($d) surfaceReviewSummary $text
                foreach axis {x y} {
                    $d.partials.$axis configure -values [regexp -all -inline {\S+} [string trim [$d.inputs.$axis get]]]
                    $d.partials.$axis set {}
                }
            }
            set message [dict get {surface {Grid reviewed. Enter a new Dataset ID and publish when ready.}
                piecewise {Intervals reviewed. Enter a new Dataset ID prefix and publish when ready.}
                rlc {Response reviewed. Enter a new Dataset ID and publish when ready.}
                laplace {Transform evaluated. Review the convergence domain and complex values.} legendre {State evaluated. Review the ordered momenta and total Hamiltonian.} variational_formal {Function reviewed. Enter a new Dataset ID to store it.} variational {Evaluation complete. Review the action, residuals and endpoint qualifications.} fourier {Fit complete. Review the coefficients and residuals.} trigonometry {Calculation complete.}} $kind]
            if {$kind eq {surface} && [dict get $r view] eq {slice}} {
                set message {Slice reviewed. Enter a new Dataset ID and publish when ready.}
            }
            if {[dict get $ticket client] eq {laplace_pulse}} {
                set message {Formal expression reviewed. Enter a new Dataset ID to store the Function.}
            }
            if {!$publishable && $kind eq {legendre}} {
                dict set states($d) revision {}
                set message {Numerical accuracy check failed. See the affected quantities below.}
            } elseif {!$publishable} {
                set message [expr {$kind eq {fourier} ? {Fit reviewed. See the report for the Graph limit.} : {Response reviewed. Native Bode publication unavailable; see the report.}}]
            }
        } else {
            set ids [dict get $r dataset_ids]
            set status [dict get $r status]
            if {$status ne {dataset_receipt_failed} && $ids ne [dict get $ticket committed]} {error {Published Dataset identities differ from the Job record. Inspect the Job before retrying.}}
            if {$kind eq {fourier} && $status in {rendered graph_failed} && ![dict get $ticket cancelled] &&
                [dict get $ticket generation] == [::GX::datasetPublicationV2DictDefault $states($d) generation 0] &&
                $ids eq [list [dict get $ticket fit dataset]]} {
                dict set states($d) publishedFit [dict merge [dict get $ticket fit] [dict create job [dict get $ticket job]]]
            }
            set text "Committed Datasets: [join $ids {, }]."
            if {[dict exists $r graph plot_id]} {append text "\nGraph: [dict get $r graph plot_id]"}
            if {[dict exists $r message]} {append text "\n[dict get $r message]"}
            set message [expr {$status eq {rendered} ? {Graph rendered.} : "Publication stopped ($status). See the recorded outputs below."}]
            if {$kind eq {legendre} && $status eq {state_stored}} {
                set message {State Dataset stored. Open it in the Dataset Browser.}
            }
            if {$kind eq {variational_formal} && $status eq {function_stored}} {
                set message {Function stored. Open its Dataset to view the formal expression.}
            }
            if {[dict get $ticket client] eq {laplace_pulse} && $status eq {function_stored}} {
                set message {Function stored. Open its Dataset to view the formal transform.}
            }
        }
        if {![info exists awaitingSource] && [dict get $r action] ne {periodic}} {::GX::FunctionViewer::setText $d.result.text $text}
        if {[info exists circle]} {
            dict set states($d) circleResult $circle
            drawCircle $d
        }
    } reason]} {finish $d $reason;return}
    if {![info exists awaitingSource]} {finish $d $message}
}

proc ::GX::PiecewiseStudy::verifyAcceptedFitSource {d token ticket summary} {
    variable states
    variable selectorWorker
    set state $states($d)
    set command [list {*}[auto_execok tclsh] $selectorWorker $::GX::scriptDir [dict get $state session] \
        [dict get $state device] [dict get $state inode] [dict get $ticket dataset]]
    if {[dict exists $ticket second]} {lappend command [dict get $ticket second]}
    set callback [list ::GX::PiecewiseStudy::acceptedFitSourceVerified $d $token [dict get $ticket nonce] $summary]
    set request [::GX::scriptJobAsync $command {} $callback \
        {timeout_ms 30000 max_bytes 16384 process_group 1 ui_lifetime 1 separate_stderr 1 label {Fitted Study source revision}}]
    dict set states($d) active sourceRecheck $request
    $d.status configure -text {Job complete. Checking the Function revision…}
}

proc ::GX::PiecewiseStudy::acceptedFitSourceVerified {d token nonce summary response} {
    variable states
    if {![current $d $token] || ![dict exists $states($d) active nonce] ||
        [dict get $states($d) active nonce] ne $nonce} return
    set state $states($d)
    set ticket [dict get $state active]
    if {[dict get $ticket cancelled]} {finish $d {Study result display cancelled. The completed Job is retained.};return}
    set failed [catch {
        if {![dict get $response ok]} {error [dict get $response error]}
        set source [dict get $response result]
        set ids [list [dict get $ticket dataset]]
        set expected [list [dict get $ticket sourceRevision]]
        if {[dict exists $ticket second]} {
            lappend ids [dict get $ticket second]
            lappend expected [dict get $ticket secondRevision]
            if {[dict get $source dataset_ids] ne $ids || [dict get $source revisions] ne $expected} {
                error {One of the fitted Function revisions changed. Run the current study again.}
            }
        } elseif {[dict get $source dataset_id] ne [lindex $ids 0] ||
            [dict get $source provider_id] ne [expr {[dict get $ticket action] eq {bounded_extrema} ? {function.piecewise_real_v1} : {function.accepted_polynomial_v1}}] ||
            ![dict get $source sampleable] || [dict get $source revision] ne [lindex $expected 0]} {
            error {The fitted Function changed. Run the study again for the current revision.}
        }
        if {[dict get $ticket generation] != [::GX::datasetPublicationV2DictDefault $state generation 0]} {
            error {The fitted Function selection changed. Run the current study again.}
        }
    } reason]
    if {$failed} {finish $d $reason;return}
    ::GX::FunctionViewer::setText $d.result.text $summary
    if {[dict exists $ticket second]} {
        finish $d {Recorded result for the two fitted Function revisions used by the completed Job.}
    } else {
        finish $d {Recorded result for the Function revision used by the completed Job.}
    }
}

proc ::GX::PiecewiseStudy::finish {d message} {
    variable states
    if {![info exists states($d)]} return
    set listener [dict get $states($d) listener]
    if {$listener ne {}} {::GX::scriptJobUnsubscribe $listener;dict set states($d) listener {}}
    set last [dict get $states($d) active]
    dict set states($d) active {}
    controls $d
    if {[dict exists $last action] && [dict get $last action] eq {periodic} &&
        [dict get $states($d) periodicSeries] eq {} && [winfo exists $d.periodic.caption]} {
        drawPeriodic $d
        $d.periodic.caption configure -text $message
    }
    if {[string length $message] > 140 || [string first "\n" $message] >= 0} {
        set previous [string trimright [$d.result.text get 1.0 end-1c]]
        if {$previous ne {}} {append previous "\n\n"}
        ::GX::FunctionViewer::setText $d.result.text "$previous$message"
        $d.result.text see end
        $d.status configure -text {See the Study report below for details.}
    } else {
        $d.status configure -text $message
    }
}
