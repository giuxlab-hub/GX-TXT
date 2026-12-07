# Focused owner regression: actual canonical geometry, no mock renderer.
if {![info exists plotCheckRefs] || [llength $plotCheckRefs]!=3} {error {Set plotCheckRefs to the three genuine v4 thermal Plot references}}
if {![info exists plotCheckOutput] || [file exists $plotCheckOutput]} {error {plotCheckOutput must name a new private directory}}
file mkdir $plotCheckOutput
set report [open [file join $plotCheckOutput receipts.tcldict] w]
try {
    foreach ref $plotCheckRefs {
        set original [::GX::PlotDatasetAPIv4::loadSpec $ref]
        set sourceBefore [::GX::PlotDatasetAPIv4::sourceFingerprint $ref]
        set kind [dict get $original config plot_type]
        set directory [file join $plotCheckOutput $kind]
        file mkdir $directory
        set spec $original
        foreach axis {x y z} lo {-100 -50 280} hi {100 50 320} {
            dict set spec axes $axis display_unit source
            dict set spec axes $axis major_step auto
            dict set spec axes $axis min $lo
            dict set spec axes $axis max $hi
        }
        set geometry [::GX::PlotDatasetAPIv4::_3dGeometry $spec $directory]
        foreach mode {auto xy_equal data_equal manual} expected {
            {0.005 0.01 0.025} {0.005 0.005 0.025} {0.005 0.005 0.005} {0.005 0.0025 0.0016666666666666668}
        } {
            dict set spec native_presentation graphics aspect_mode $mode
            dict set spec native_presentation graphics aspect_ratio {1;2;3}
            dict set spec native_presentation graphics projection perspective
            set descriptor [::GX::PlotDatasetAPIv4::_3dDescriptor $spec $geometry]
            set layer [lindex [dict values [dict get $descriptor layers]] 0]
            set matrix [split [dict get $layer local_transform] {;}]
            foreach index {0 5 10} value $expected {
                if {abs([lindex $matrix $index]-$value)>1e-12} {error "Incorrect $kind/$mode scale: $matrix"}
            }
            if {[lindex $matrix 12]!=0 || [lindex $matrix 13]!=0} {error "Integer ranges must remain centered: $matrix"}
            if {[dict get $descriptor view projection] ne {perspective}} {error {Projection was not propagated}}
            ::GX::PlotDatasetAPIv4::_render3DDescriptor $descriptor [file join $directory $mode.png]
            puts $report [list $kind $mode transform $matrix aspect [dict get $descriptor scientific_figure aspect_policy] source $sourceBefore]
        }
        foreach axis {x y z} step {40 30 12} {dict set spec axes $axis major_step $step;dict set spec native_presentation axes ${axis}_format %.2f}
        dict set spec native_presentation graphics aspect_mode auto
        set ticks [::GX::PlotDatasetAPIv4::_3dDescriptor $spec $geometry]
        if {[dict get $ticks scientific_figure tick_labels] ne {{-100.00 -60.00 -20.00 20.00 60.00 100.00} {-50.00 -20.00 10.00 40.00} {280.00 292.00 304.00 316.00}}} {error {Major steps or explicit numeric formats were ignored}}
        ::GX::PlotDatasetAPIv4::_render3DDescriptor $ticks [file join $directory explicit_ticks.png]
        dict set spec axes x major_step .00001
        if {![catch {::GX::PlotDatasetAPIv4::_3dDescriptor $spec $geometry}]} {error {Unbounded major tick count accepted}}
        dict set spec axes x major_step auto
        foreach ratio {{0;1;1} {-1;1;1} {Inf;1;1} {NaN;1;1} {1;2}} {
            dict set spec native_presentation graphics aspect_mode manual
            dict set spec native_presentation graphics aspect_ratio $ratio
            if {![catch {::GX::PlotDatasetAPIv4::_3dDescriptor $spec $geometry}]} {error "Invalid manual aspect accepted: $ratio"}
        }
        if {[::GX::PlotDatasetAPIv4::sourceFingerprint $ref] ne $sourceBefore} {error {Source changed during presentation checks}}
    }
    foreach label {{X [mm]} {X (mm)} X} expected {{X [mm]} {X (mm)} {X (mm)}} {
        if {[::GX::PlotDatasetAPIv4::_3dUnitLabel $label mm] ne $expected} {error {Duplicate or missing unit label}}
    }
    foreach label {{X [mm]} {X (mm)}} {
        if {[::GX::PlotDatasetAPIv4::_3dUnitLabel $label cm mm] ne {X (cm)}} {error {Converted unit label retained the old unit}}
    }
    foreach {label unit source expected} {
        {T [K]} °C K {T (°C)}
        {μ detector [mV]} V mV {μ detector (V)}
        {μ(x) [µm]} um m {μ(x) [µm]}
        {length (μm)} µm m {length (μm)}
        {T (degC)} °C K {T (degC)}
        {Δ x (µm)} m m {Δ x (µm) (m)}
        {μ(x) at 20 °C} {} {} {μ(x) at 20 °C}
        {flux [V/(m*s)]} {V/(m*s)} {} {flux [V/(m*s)]}
        {flux (V/(m*s))} U {V/(m*s)} {flux (U)}
    } {
        set actual [::GX::PlotDatasetAPIv4::_3dUnitLabel $label $unit $source]
        if {$actual ne $expected} {error "Expected caption '$expected', received '$actual'"}
    }
    puts $report [list result PASS]
} finally {close $report}
