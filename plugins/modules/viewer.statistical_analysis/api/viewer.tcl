# SPDX-License-Identifier: GPL-3.0-or-later
# GUI backend loading is separate from public headless API activation.
if {![llength [info commands ::GX::StatisticalAnalysisViewer::action]]} {source [file join [file dirname [file dirname [info script]]] handlers.tcl]}
