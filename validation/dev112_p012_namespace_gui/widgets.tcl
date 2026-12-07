package require Tk
set framework [file normalize [lindex $argv 0]]
namespace eval ::GX {variable currentSession /tmp}
source [file join $framework app gui portable_namespace_gui.tcl]
set review [dict create archive_sha256 abc unresolved_source_dataset_ids {missing} namespaces [dict create A A_001] datasets [dict create d d_001] groups {} collisions [dict create d [dict create existing_namespace A destination_namespace A_001 existing_label Label existing_sha256 old incoming_sha256 new dependencies {graph1} replace_reason {}] e [dict create existing_namespace A destination_namespace A_001 existing_label Other existing_sha256 old incoming_sha256 new dependencies {} replace_reason protected]]]
::GX::NamespaceGui::importReviewed $review
update
set w .gxNamespaceZip
if {![winfo exists $w.details.c1.replace] || [$w.details.c1.replace instate disabled]} {error {ordinary reference blocked replacement}}
if {![$w.details.c2.replace instate disabled]} {error {technical refusal not honored}}
set ::GX::NamespaceGui::state(archive) example.zip
::GX::NamespaceGui::importCommit
if {[string first {Choose a resolution} [$w.status cget -text]]<0} {error {missing collision choice was accepted}}
set ::GX::NamespaceGui::decisions(d) keep_both
set ::GX::NamespaceGui::decisions(e) keep_both
rename ::GX::NamespaceGui::start ::GX::NamespaceGui::originalStart
proc ::GX::NamespaceGui::start {operation args callback} {set ::observed [list $operation $args]}
::GX::NamespaceGui::importCommit
if {[dict get [lindex $::observed 1] decisions d] ne {keep_both}} {error {choice not forwarded}}
puts PASS
exit
