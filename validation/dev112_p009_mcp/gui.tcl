# Normal GUI startup with private configuration and a bounded author observer.
set framework [file normalize [lindex $argv 0]]
set evidence [file normalize [lindex $argv 1]]
set argv0 __p009_mcp_gui__
set argv {}
source [file join $framework gxtxt_pipeline.tcl]
proc bgerror {message} {
    set f [open [file join $::evidence BGERROR.txt] a];puts $f "$message\n$::errorInfo";close $f
}
::GX::main
proc observe {} {
    set f [open [file join $::evidence STATE.txt] w]
    puts $f [list status $::GX::McpPanel::state(status) health $::GX::McpPanel::state(health) errors $::GX::McpPanel::state(errors) busy $::GX::McpPanel::state(busy) geometry [wm geometry .] focus [focus]]
    close $f
    set command [file join $::evidence COMMAND.tcl]
    if {[file isfile $command]} {file rename $command [file join $::evidence COMMAND.running];source [file join $::evidence COMMAND.running];file delete [file join $::evidence COMMAND.running]}
    after 150 observe
}
after 500 {::GX::configurationOpenPage mcp;observe}
after 180000 {destroy .;exit}
