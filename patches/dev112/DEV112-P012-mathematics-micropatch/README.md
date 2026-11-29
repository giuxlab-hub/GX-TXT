# GX-TXT P012 -- Mathematics Explorer Analysis Micropatch

## Italiano

**Micropatch opzionale per GX-TXT P012:** crea una copia separata per gli esercizi di analisi matematica con il provider scalare delle funzioni reali. Non sostituisce la P012 originale e non è la P013.

L'installer verifica cinque file della P012 mediante SHA-256, crea una nuova copia del framework, risolve i riferimenti della libreria Native3D e del profilo Host, aggiorna provider e catalogo e installa localmente dipendenze Python recuperate dai repository Debian configurati. Non modifica i dati scientifici o l'installazione sorgente.

**Requisiti:** Debian 13 amd64, Python 3.13, python3-venv, APT, Tk, una P012 esatta non modificata e spazio per una seconda copia completa.

Scarica e verifica lo ZIP, estrailo, apri un terminale nella directory estratta ed esegui:

    /usr/bin/python3 -I install.py "$HOME/gx-txt" "$HOME/gx-txt-p012-algebra"
    "$HOME/gx-txt-p012-algebra/avvia-gxtxt-algebra"

La destinazione dev'essere nuova, esterna alla sorgente. Il launcher utilizza configurazione, Jobs e Resources separati. Sono inclusi installer, LEGGIMI italiano, guida inglese e licenza GPL-3.0-or-later; non sono inclusi Session, screenshot o pacchetti Debian di prova.

## English

This optional P012 micro-patch creates a separate local framework copy for scalar Mathematics Explorer algebra; it does **not** replace your P012 installation or claim to be P013.

The installer checks five exact P012 file hashes, copies the framework, resolves native library and host runtime locations, and re-pins the scalar model provider/catalog. It obtains missing Debian Python dependencies from configured APT repositories when run. Source integrity checks remain enabled.

**Requirements:** Debian 13 amd64, Python 3.13, python3-venv, APT, Tk, an unchanged P012 installation and disk space for a second copy. After extracting the ZIP, follow README.en.md or LEGGIMI.md using the two commands above.

The installer is licensed GPL-3.0-or-later and is limited to the scalar-function provider. Specialized providers retain P012 limitations.

### Original release files

| File | SHA-256 |
| --- | --- |
| DEV112-P012-mathematics-micropatch.zip | 08e7756957a75702178aad3b32f55241010b4d03a04a33eea2b68f7742c4231a |
| Approved install.py | 5150f1ccd9efefe784bbf772a3cdac3b34372b8b1d0e493bfe8a5a6d1b74294e |
| Approved LEGGIMI.md | a0697eb43e755340d9c50025ba1f6ac60256507be213d8d953815e0017a9522f |
| Approved COPYING | 3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986 |

[Installation instructions and source verification](https://github.com/giuxlab-hub/GX-TXT/tree/maintenance/dev112/patches/dev112/DEV112-P012-mathematics-micropatch)
