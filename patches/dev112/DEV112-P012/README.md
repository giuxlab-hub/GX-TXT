# GX-TXT DEV112-r2 P012 — Mathematics and Scientific Workspaces

## Italiano

La **P012** è un aggiornamento che si applica **esclusivamente allo stato esatto post-P011-bis**. Il deposito è stato accettato e il pacchetto reversibile ha superato le verifiche registrate di applicazione, rollback e recupero dopo interruzione. La pubblicazione GitHub non installa né attiva il framework.

### Novità principali

- **Mathematics Explorer:** Function Dataset con definizione matematica, parametri, domini, unità e provenienza; algebra tra funzioni ammesse, composizione e studio di modelli, salvataggio e pubblicazione di nuovi risultati.
- **Workspace scientifici:** Algebra Canvas, History, gestione dei documenti, import/export ZIP e guida F1 illustrata con esempi.
- **Dataset Browser e Scientific Worksheet:** controllo di Group e Variables, numeri con virgola decimale, tempi, etichette e unità, pubblicazione di Dataset e grafici e recupero di operazioni interrotte.
- **Curve Viewer, Curve Fitter e Plot v3/v4:** miglioramenti di assi, etichette Unicode, unità di visualizzazione, grafici 2D/3D, Workspace e rendering.
- **Scripting Python e GNU Octave:** API scientifiche pubbliche per il calcolo con Function Dataset, fitting e pubblicazione tracciabile.

I dettagli e le verifiche sono documentati negli archivi di origine. I tempi di risposta di Session molto grandi dipendono da storage, Group e Job; le osservazioni storiche non sono garanzie universali.

### Download dell'archivio di consegna originale

L'archivio TAR.GZ originale ha dimensioni superiori al massimo ammesso per un singolo allegato GitHub. È stato suddiviso in tre **parti identiche ai byte originali** senza ricompressione né trasformazione. Scaricare `.part-001`, `.part-002`, `.part-003`, `SHA256SUMS` e `SHA256SUMS.complete`, riunirli nella stessa cartella ed eseguire:

```sh
sha256sum -c SHA256SUMS
cat DEV112-P012-mathematics-and-scientific-workspaces.tar.gz.part-001 \
    DEV112-P012-mathematics-and-scientific-workspaces.tar.gz.part-002 \
    DEV112-P012-mathematics-and-scientific-workspaces.tar.gz.part-003 \
    > DEV112-P012-mathematics-and-scientific-workspaces.tar.gz
sha256sum -c SHA256SUMS.complete
```

L'SHA-256 dell'archivio ricomposto deve essere **525e520acada96517aeeaf975a305174a837b37b08a677029ddddd304d57cbde**.

Estrarre il TAR.GZ completo in una cartella autonoma; leggere `packet/INSTALLAZIONE.md` e `packet/patch/atomic/INSTALL.md`. L'installer richiede la **copia esatta P011-bis fermata**, con autorizzazione all'installazione e ricevute esterne per il recupero/rollback. **Non usare `apply.py` da solo né attivare servizi mediante la semplice pubblicazione.**

### Manuali e materiali

- [GX-TXT — software, manuali e guide in italiano](https://giux-lab.it/software/gx-txt/)
- [Manifesti sorgente e istruzioni di installazione](https://github.com/giuxlab-hub/GX-TXT/tree/maintenance/dev112/patches/dev112/DEV112-P012)

## English

**P012 requires the exact accepted DEV112-r2 P011-bis source state.** The final packet passed its recorded transaction checks, including normal apply/rollback and bounded interruption recovery. Publishing it does not install or activate any software.

### Highlights

- **Mathematics Explorer:** stored Function Datasets with formulas, domains, parameters, units and provenance; admitted algebra, mathematical studies and publication.
- **Scientific Workspaces:** Algebra Canvas, retained scientific History, saved/reopened documents, ZIP import/export and illustrated F1 guides.
- **Dataset Browser/Scientific Worksheet:** Group/Variable handling, decimal-comma and elapsed-time imports, guarded recovery and scientific publishing.
- **Curve Viewer/Fitter and Plot v3/v4:** physical/display units, scientific Unicode labels, 2D/3D views, renderer and Workspace improvements.
- **Python and GNU Octave:** public API operations for declared Function and fitting workflows.

Original scientific observations and qualifying environments are preserved in the delivery. Large-Session performance varies with storage, grouping, Session layout and Job characteristics.

### Reconstruct the unmodified original delivery

GitHub enforces a per-asset size limit, so the original delivery was divided into three byte-preserving parts. Download the three numbered `.part-00N` files, `SHA256SUMS` and `SHA256SUMS.complete`, then:

```sh
sha256sum -c SHA256SUMS
cat DEV112-P012-mathematics-and-scientific-workspaces.tar.gz.part-001 \
    DEV112-P012-mathematics-and-scientific-workspaces.tar.gz.part-002 \
    DEV112-P012-mathematics-and-scientific-workspaces.tar.gz.part-003 \
    > DEV112-P012-mathematics-and-scientific-workspaces.tar.gz
sha256sum -c SHA256SUMS.complete
```

The reconstructed delivery must have SHA-256 **525e520acada96517aeeaf975a305174a837b37b08a677029ddddd304d57cbde**.

Use the complete original package and read its installation instructions. Installation/rollback requires a stopped, exact P011-bis source target and separate owner authorization. The full framework source is already embedded in the accepted original delivery; no additional standalone source archive is published.

- [GX-TXT English software documentation and guides](https://giux-lab.it/en/programs/gx-txt/)
- [Source manifests and original installation instructions](https://github.com/giuxlab-hub/GX-TXT/tree/maintenance/dev112/patches/dev112/DEV112-P012)

### Original archive and release checksums

| File | SHA-256 |
| --- | --- |
| DEV112-P012-mathematics-and-scientific-workspaces.tar.gz.part-001 | 6fcc0c86295852b19901c7ad2aaaeb7486ed6632e86ab4ac1238c42585d29c13 |
| DEV112-P012-mathematics-and-scientific-workspaces.tar.gz.part-002 | 329c9399a7178cab847b97aa566f97286f03ddcddc165496b8281dace21c8d36 |
| DEV112-P012-mathematics-and-scientific-workspaces.tar.gz.part-003 | d4c3de3038f4adb6f6acdbcfa3a0b639ca3907b3c3246b9d87d1491339475011 |
| Original reconstructed DEV112-P012-mathematics-and-scientific-workspaces.tar.gz | 525e520acada96517aeeaf975a305174a837b37b08a677029ddddd304d57cbde |

The complete accepted archive already embeds the framework source and all read contracts required by the approved packet. No separate duplicate source archive or intermediate snapshot files are uploaded. Removing these from the accepted original archive would invalidate the manifest and require a new qualified release.

The file `SHA256SUMS` verifies the three downloadable parts; `SHA256SUMS.complete` verifies the concatenated original archive.
