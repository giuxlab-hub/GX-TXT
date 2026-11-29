# GX-TXT P012 Mathematics Explorer -- Local Analysis Micropatch

This optional patch prepares a SEPARATE local GX-TXT P012 framework copy for scalar real-function algebra exercises. It does NOT replace an installed P012, is NOT a cumulative framework patch, and is NOT P013.

## Scope
The installer checks five original P012 SHA-256 files, copies the framework to a new directory, resolves the Native3D library and host runtime dependencies, and updates the scalar provider, profile and catalog pins in the copy. The source-admission checks remain enabled. Specialized providers retain their P012 requirements.

## Requirements
Debian 13 amd64, Python 3.13, python3-venv, Tk, Debian APT repositories and enough space for an additional framework copy. The installer downloads missing Debian Python packages when run; they are not bundled in this ZIP.

## Install
Extract the ZIP and open a terminal inside the extracted folder. Run:

    /usr/bin/python3 -I install.py "$HOME/gx-txt" "$HOME/gx-txt-p012-algebra"
    "$HOME/gx-txt-p012-algebra/avvia-gxtxt-algebra"

The first path must be an unchanged, exact P012 framework root with VERSION.txt, PATCH_LEVEL.txt, core/ and plugins/. The second path must be NEW and outside the source framework. The launcher has separate XDG configuration, Jobs and Resources.

To return to ordinary P012, stop the copied instance and launch your original GX-TXT. Preserve any work from the separate copy before removing it. This is only a scalar mathematical-model local fix, not a promise of compatibility with unrelated providers. The fully qualified future P013 version will supersede this optional local workaround.

The original Italian instructions are in LEGGIMI.md. Installer license: GNU GPL-3.0-or-later, complete text in COPYING. Third-party packages preserve their own licenses.
