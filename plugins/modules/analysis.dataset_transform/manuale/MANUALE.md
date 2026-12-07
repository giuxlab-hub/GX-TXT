# Dataset Transform — manuale d'uso illustrato

**Dataset Transform 1.0.0**, ID `analysis.dataset_transform`. Rilascio del modulo autonomo, 3 dicembre 2026.

**Compatibilità dichiarata:** GX-TXT DEV112 dalla P013 in poi, con le estensioni CORE integrate. È utilizzabile anche la P012 con tutte le micropatch applicabili fino alla MP035 (010–018 e 020–035; MP020 sostituisce la ritirata MP019). Il collaudo è stato effettuato su P012-algebra; P013 e successive sono il riferimento dichiarato di distribuzione, non versioni già verificate. Una P012 senza micropatch non è supportata.

**Installazione:** Configuration → Modules → Plugin Manager… → Install…; selezionare `analysis.dataset_transform-1.0.0.zip` senza estrarlo. Abilitare poi Dataset Transform in Analysis & Services. Il pacchetto non contiene file CORE o micropatch. Non impone vincoli di versione del framework, né aggiunge verifiche di hash o librerie di sistema. Su una copia di sviluppo con il modulo precedente non gestito dal Plugin Manager, conservare la cartella precedente fuori dall'albero dei plugin prima della prima installazione gestita. Per aggiornamenti gestiti successivi usare Update selected… con una versione più recente del modulo.

Il modulo permette di preparare nuovi Dataset canonici a partire da Dataset già presenti nella Sessione. Le trasformazioni sono eseguite dal CORE: non occorre programmare, esportare i dati per modificarli o chiamare direttamente una API. I Dataset originali non vengono sovrascritti. Questa versione espone trentaquattro scelte GUI collaudate nel rispettivo perimetro: `build_family`, `curve_bundle` (`long` e `wide`), `extract_family_member`, `split_family`, `concat_rows`, `project_variables`, `subset_rows`, `rename_reorder`, `sort_rows`, `reverse_rows`, `reverse_range`, `reverse_sequence`, `merge_columns`, `join_by_key`, `combine_selection`, `convert_units`, `calibrate_variables`, `transform_xy`, `baseline_correct`, `log_variables`, `smooth_curve`, `polar_coordinates`, `resample_grid`, `align_by_coordinate`, `add_identifiers`, `lag_lead`, `missing_values`, `duplicate_rows`, `group_rows`, `grouped_aggregation`, `pivot_long_wide`, `pivot_wide_long`, `split_intervals` e `transpose_table`. Tutte le 34 scelte hanno superato la matrice positiva Preview/Run dello step 22: 37 risultati canonici byte-identici ai riferimenti, schema e provenienza verificati, 244 payload originali invariati. Il rapporto di rilascio documenta anche le verifiche conclusive e i limiti. Le schermate sono reali; i numeri sovrapposti rimandano ai controlli descritti.

**Interfaccia 1.0.0, invariata rispetto alla 0.38.0 (MP035):** partire dal capitolo 45 per la disposizione adattiva, la ricerca di variabili e i messaggi di errore. Nei capitoli delle singole operazioni, le nuove tavole 183–224 mostrano le configurazioni attuali, ricostruite nella GUI reale a partire dai casi precedentemente collaudati. Le tavole 1–182 restano la documentazione storica dei risultati e delle modalità originarie: non riproducono tutte la disposizione attuale. I numeri e i commenti di ciascuna tavola si riferiscono a quella precisa versione. Gli ID delle operazioni e le ricette non sono cambiati. Prima di pubblicare usare un ID libero. Per l’anteprima non distruttiva vedere il capitolo 44.

## Indice

1. [Attivazione](#1-attivazione)
2. [Sorgenti e configurazione](#2-sorgenti-e-configurazione)
3. [Build Family](#3-build-family)
4. [Esecuzione e Dataset risultante](#4-esecuzione-e-dataset-risultante)
5. [Curve Bundle Long](#5-curve-bundle-long)
6. [Curve Bundle Wide](#6-curve-bundle-wide)
7. [Provenienza, unità e incertezze](#7-provenienza-unità-e-incertezze)
8. [Messaggi e limiti](#8-messaggi-e-limiti)
9. [Extract Family Member](#9-extract-family-member)
10. [Split Family](#10-split-family)
11. [Concatenate Rows](#11-concatenate-rows)
12. [Project Variables](#12-project-variables)
13. [Subset Rows](#13-subset-rows)
14. [Rename/Reorder](#14-renamereorder)
15. [Sort Rows](#15-sort-rows)
16. [Reverse Rows](#16-reverse-rows)
17. [Reverse Range](#17-reverse-range)
18. [Reverse Sequence](#18-reverse-sequence)
19. [Merge Columns](#19-merge-columns)
20. [Join by Key](#20-join-by-key)
21. [Combine Selection](#21-combine-selection)
22. [Convert Units](#22-convert-units)
23. [Calibrate Variables](#23-calibrate-variables)
24. [Transform XY](#24-transform-xy)
25. [Strumenti complementari e confini della versione](#25-strumenti-complementari-e-confini-della-versione)
26. [Baseline Correction](#26-baseline-correction)
27. [Logarithmic Variables](#27-logarithmic-variables)
28. [Selettori Namespace e Dataset](#28-selettori-namespace-e-dataset)
29. [Smooth Curve](#29-smooth-curve)
30. [Polar Coordinates](#30-polar-coordinates)
31. [Resample Grid](#31-resample-grid)
32. [Align by Coordinate / Time](#32-align-by-coordinate--time)
33. [Add Identifiers — lineage nativo](#33-add-identifiers--lineage-nativo)
34. [Lag / Lead Columns](#34-lag--lead-columns)
35. [Missing Values](#35-missing-values)
36. [Duplicate Rows](#36-duplicate-rows)
37. [Group Rows](#37-group-rows)
38. [Grouped Aggregation](#38-grouped-aggregation)
39. [Pivot Long to Wide](#39-pivot-long-to-wide)
40. [Pivot Wide to Long](#40-pivot-wide-to-long)
41. [Split by Intervals](#41-split-by-intervals)
42. [Transpose Matrix/Table](#42-transpose-matrixtable)
43. [Interfaccia contestuale](#43-interfaccia-contestuale)
44. [Anteprima non distruttiva](#44-anteprima-non-distruttiva)
45. [Interfaccia adattiva e ricerca](#45-interfaccia-adattiva-e-ricerca)

## 1. Attivazione

Aprire una Sessione con i Dataset da trasformare. In **Configuration → Modules → Analysis & Services** individuare `Dataset Transform`. Se il modulo è OFF, attivarlo con **Enable module**. Lo stato deve diventare ON e Health deve indicare Available. Se il modulo non compare, controllare che sia installato nella versione di GX-TXT effettivamente aperta. Non confondere l'attivazione con l'inclusione nel prossimo Run.

![Tavola 1 — attivazione di Dataset Transform 0.2.0](immagini/01_attivazione.jpg)

*Tavola 1 (storica).* (1) Configuration; (2) Modules; (3) Analysis & Services; (4) ricerca; (5) modulo selezionato con versione e stato ON; (6) pulsante Enable module/Disable module, secondo lo stato. La schermata mostra il modulo già attivo.

## 2. Sorgenti e configurazione

Aprire **Analysis** e individuare il riquadro Dataset Transform. Nell’interfaccia attuale selezionare prima i Dataset in **1. Source datasets**, quindi **Category** e **Operation** in **2. Operation and parameters**. Le tavole storiche che seguono mostrano l’organizzazione precedente; usare il capitolo 45 e le nuove tavole delle singole operazioni per la navigazione attuale. Il valore iniziale è `build_family`. La casella **Run / recalculate now** include il modulo nel prossimo Run. Nella stessa pagina scorrere fino a **Dataset sources (Analysis Source Map API v1)**. `primary` è il ruolo della sorgente principale; **Namespace** filtra le scelte della singola sorgente; **Dataset ID** seleziona un Dataset canonico compatibile in quel namespace (micropatch 013, vedere capitolo 28). Per aggiungere altre sorgenti usare **+ Add source**; compaiono ruoli come `source2`, `source3` ecc. **Remove** elimina una sorgente aggiuntiva dalla configurazione, non il suo Dataset. La sorgente primaria non è rimovibile. Usare nei membri esattamente il ruolo visualizzato, non il nome del Dataset.

![Tavola 2 — configurazione della famiglia a due assi](immagini/02_build_family.jpg)

*Tavola 2 (storica).* (1) Run / recalculate now; (2) Operation; (3) Family axis 1 ID e unità; (4) Family axis 2 ID e unità; (5) tabella Ordered curve members; (6) + Add; (7) Remove; (8) colonne del filtro; (9) colonne delle coordinate numeriche di famiglia. L'opzione Curve Bundle representation visibile più in basso viene ignorata in Build Family.

![Tavola 3 — nome di uscita e mappa delle sorgenti](immagini/03_sorgenti.jpg)

*Tavola 3 (storica) (interfaccia storica precedente alla micropatch 013).* (1) New Dataset ID; (2) + Add source; (3) Source ID; (4) Dataset ID; (5) Remove sorgente. L'esempio associa i cinque Dataset delle calibrazioni a cinque ruoli. Scorrere la pagina quando la tabella dei membri occupa tutta la finestra.

### Tabella dei membri

Ogni riga di **Ordered curve members (one row per curve)** rappresenta una curva. Una stessa sorgente può comparire più volte, ad esempio selezionando due rami distinti o due variabili Y diverse. Usare **+ Add** per aggiungere una riga e **Remove** per rimuoverla. L'ordine delle righe determina l'ordine dei membri. I campi identificativi sono testuali in questa versione: leggere gli ID canonici delle variabili nel pannello Dataset e riportarli esattamente; non è necessario scrivere codice. L'uso di una variabile inesistente viene rifiutato dal CORE.

| Campo inglese | Significato e impostazione |
|---|---|
| Source role | Ruolo della sorgente associata nella tabella Dataset sources; default `primary`. |
| X variable ID | ID canonico della coordinata X; default `x`. |
| Y variable ID | ID canonico della coordinata Y; default `y`, distinto da X. |
| Exact filter variable ID (optional) | ID della variabile da filtrare; lasciare vuoto per mantenere tutte le righe. |
| Exact filter value | Valore esatto per il filtro. Inserirlo quando il campo precedente è valorizzato. Non è un'espressione regolare. |
| Axis 1 coordinate (family only) | Valore numerico finito del primo asse della famiglia. |
| Axis 2 coordinate (family only) | Valore numerico finito del secondo asse, se dichiarato; vuoto altrimenti. |

**New Dataset ID** (default `dataset.family`) deve essere un ID nuovo. Il nome è esatto e non viene sostituito automaticamente: usare un nuovo ID per ogni risultato che si desidera conservare. Nessuna sovrascrittura dei Dataset sorgenti. I dati sono pubblicati nel formato scelto automaticamente dal CORE.

## 3. Build Family


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 183 — Build Family, interfaccia attuale](immagini/183_current_build_family.jpg)

*Tavola 183.* (1) Category; (2) Operation; parametri e tabella ripetibile; scorrere in basso per la destinazione e Preview result…. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: digitized.zhong_ayrom_fig2b_iv.c01.curves; source2: digitized.zhong_ayrom_fig2b_iv.c02.curves; source3: digitized.zhong_ayrom_fig2b_iv.c03.curves; source4: digitized.zhong_ayrom_fig2b_iv.c04.curves; source5: digitized.zhong_ayrom_fig2b_iv.c05.curves. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.

![Tavola 184 — Build Family, continuazione](immagini/184_current_build_family_continuation.jpg)

*Tavola 184.* Continuazione della stessa configurazione; (3) Preview result… in fondo al riquadro. Le righe mantengono l’ordine originale della ricetta.


`build_family` produce una famiglia in formato long, con uno o due assi numerici di parametrizzazione. X e Y sono le coordinate di ogni curva; le coordinate di famiglia sono invece costanti assegnate al membro e descrivono, per esempio, temperatura, resistenza, ramo o indice di replica. Le combinazioni devono essere univoche; con due assi il CORE richiede una griglia rettangolare completa. Le curve possono avere griglie X e conteggi diversi.

Impostare **Operation** a `build_family`. In **Family axis 1 ID (Build Family only)** scrivere un identificatore distinto dalle colonne di output (esempio `temperature`). Il valore iniziale è `family`. **Family axis 1 unit (Build Family; 1 = dimensionless)** è l'unità dell'asse, default `1` per grandezze adimensionali. Per un solo asse lasciare vuoto **Family axis 2 ID (Build Family; optional)** e tutte le coordinate Axis 2. Per due assi usare ID distinti e indicare **Family axis 2 unit (Build Family; 1 = dimensionless)** (default `1`). Le coordinate sono finite e numeriche. Non occorre modificare le unità fisiche X/Y dei Dataset originali per assegnare questi parametri.

### Esempio: cinque calibrazioni della caratteristica del circuito di Chua

Si parte dai cinque Dataset C01–C05 pubblicati da Curve Digitalizer. Ognuno contiene il ramo sinistro e quello destro. Nella Sessione di esempio gli ID sono `digitized.zhong_ayrom_fig2b_iv.c01.curves` … `digitized.zhong_ayrom_fig2b_iv.c05.curves`. Usare i ruoli mostrati nella tavola 3. In ogni membro selezionare `x` (V) e `y` (mA); filtrare la variabile `curve_id` con il valore del ramo interessato. Nell'esempio verificato, gli ID stabili dei due rami sono:

- sinistro: `e1a0dcfc-f62f-4822-96c5-4d4203593812`;
- destro: `127e94e3-b5d4-4d6c-8251-9d29c813394a`.

Questi ID appartengono alla digitalizzazione specifica; in un'altra Sessione leggere i valori effettivi della colonna `curve_id`. Non usare soltanto il prefisso mostrato nel campo ristretto della GUI. Creare due righe per ciascuna sorgente. Impostare `branch` e `calibration_index` come nomi degli assi, entrambi con unità `1`.

| Source role | Ramo sinistro: Axis 1, Axis 2 | Ramo destro: Axis 1, Axis 2 |
|---|---|---|
| primary | -1, 1 | +1, 1 |
| source2 | -1, 2 | +1, 2 |
| source3 | -1, 3 | +1, 3 |
| source4 | -1, 4 | +1, 4 |
| source5 | -1, 5 | +1, 5 |

Usare `chua.fig2b.calibration_family.manual_example` come New Dataset ID, se libero. Eseguire come nel capitolo seguente. Il risultato verificato con modulo 0.2.0 contiene **145 righe, 10 membri, 75 punti sinistri e 70 destri**, con X/Y e riferimenti originali identici al precedente Dataset della Sessione. Non vengono creati punti intermedi, né si riempie la regione illeggibile della figura storica. Le cinque calibrazioni sono realizzazioni della stessa fonte, non cinque misure fisiche indipendenti.

Per costruire una famiglia a un solo asse, usare per esempio `member_index` e assegnare 1…10 alle dieci curve. Questa modalità è stata provata; non specificare il secondo asse.

## 4. Esecuzione e Dataset risultante

Selezionare **Run / recalculate now** nel modulo. Deselezionare le analisi non necessarie per questa trasformazione. Passare alla scheda **Run** e verificare il piano: Dataset Transform deve essere incluso; eventuali altri moduli non scelti sono SKIPPED. Se necessario, aggiornare il piano con **Refresh plan**. Premere **Run enabled analyses**. Attendere la conclusione effettiva del Job, evitando altre operazioni Dataset contemporanee. Se il Run riesce, il messaggio indica **Selective analysis completed**. Il piano può tornare PENDING per una successiva esecuzione: verificare il messaggio dell'ultimo Run e l'effettiva presenza dell'output, non soltanto la riga del piano.

![Tavola 4 — esecuzione terminata](immagini/04_run.jpg)

*Tavola 4 (storica).* (1) Run enabled analyses; (2) Refresh plan; (3) Execution plan; (4) messaggio Selective analysis completed. Il log sottostante è escluso dalla figura perché contiene percorsi di sistema; nella GUI si può leggere l'esito e usare Copy log per diagnosticare un errore.

Aprire **Dataset** e individuare il nuovo ID nel ramo `module → analysis.dataset_transform`. Il risultato è ora disponibile come sorgente per Replicate Curve Analysis, Curve Fitter e gli altri moduli compatibili. La semplice selezione nella lista non è necessariamente l'attivazione del Dataset: per le operazioni successive usare il selettore di sorgente del modulo interessato.

![Tavola 5 — risultati canonici nel catalogo Dataset](immagini/05_dataset.jpg)

*Tavola 5 (storica).* (1) Dataset; (2) ramo analysis.dataset_transform; (3) Dataset prodotto selezionato nell'albero. I Dataset originali restano disponibili. La tabella dei dati non è mostrata in questa figura: si vede il catalogo dei risultati, non un'anteprima numerica.

La configurazione del modulo può essere salvata tramite **Sessions → Session → Save configuration**. Prima di ripetere una trasformazione già pubblicata, cambiare New Dataset ID; il modulo non sovrascrive l'output esistente. Il report in inglese `transform_report.txt` riporta l'operazione, ID, numero di righe e membri, rappresentazione e autorità di calcolo. Non è un grafico né un nuovo esperimento numerico.

## 5. Curve Bundle Long


**Configurazione nell’interfaccia 0.38.0 — long.**

![Tavola 185 — Curve Bundle — long, interfaccia attuale](immagini/185_current_curve_bundle.jpg)

*Tavola 185.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: digitized.zhong_ayrom_fig2b_iv.c01.curves. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Scegliere `curve_bundle` in **Operation**. I campi Family axis 1/2 e le coordinate di famiglia vengono ignorati (rimangono visibili). In **Curve Bundle representation (Curve Bundle only)** scegliere `long` (default). **Absolute X tolerance** è ignorata in Long. Aggiungere i membri, selezionando ruoli, X/Y ed eventuali filtri. Impostare un nuovo ID e avviare Run. Il formato `curve_family.table` conserva ogni X/Y, l'identità di membro e la provenienza della riga; non allinea le griglie.

![Tavola 6 — Curve Bundle Long](immagini/06_bundle_long.jpg)

*Tavola 6 (storica).* (1) Operation; (2) due membri; (3) Curve Bundle representation = long; (4) Absolute X tolerance, non usata; (5) New Dataset ID; (6) Add source. Nell'esempio si usa `primary` per entrambi i rami C01, filtrati per curve_id. Il risultato verificato è `chua.bundle.gui02.long`, 29 punti (15 sinistri + 14 destri), senza interpolazione. Con griglie diverse questo formato mantiene i campioni originali.

## 6. Curve Bundle Wide


**Configurazione nell’interfaccia 0.38.0 — wide.**

![Tavola 186 — Curve Bundle — wide, interfaccia attuale](immagini/186_current_curve_bundle_wide.jpg)

*Tavola 186.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: replicate.Chua_Fig2b_left_calibration.profile. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Scegliere `curve_bundle`, quindi `wide`. Si ottiene una tabella `table.generic` con X comune, una colonna Y per membro (`y_member1`, `y_member2` ecc.) e gli ordinali originali (`source_row_member1`, `source_row_member2` ecc.). I membri devono avere uguale numero di righe, uguale unità X e coordinate X compatibili riga per riga. L'ordine dei campioni è quello di ogni membro; Wide non esegue ordinamento, interpolazione o associazione per vicinanza.

![Tavola 7 — Curve Bundle Wide, griglia esatta](immagini/07_bundle_wide.jpg)

*Tavola 7 (storica).* (1) Operation; (2) membri con X=`parameter` e Y=`y_mean`/`y_median`; (3) representation=`wide`; (4) Absolute X tolerance=0.0; (5) New Dataset ID; (6) sorgente primaria; (7) Reset ripristina la tolleranza predefinita. Il caso provato usa la stessa sorgente `replicate.Chua_Fig2b_left_calibration.profile`, con 200 righe. Due statistiche vengono affiancate sulla stessa griglia senza ricalcolarle. Output: `chua.bundle.gui02.wide.exact`, 200 righe; il confronto numerico binary64 con X/Y1/Y2 e ordinali originali è esatto.

### Tolleranza X esplicita

**Absolute X tolerance (Wide only; in X units)** è una soglia assoluta non negativa, non una percentuale. Il default 0 richiede coincidenza esatta. La X pubblicata è sempre quella del primo membro; per ogni riga le X degli altri membri devono differire dalla prima al massimo della soglia impostata. Le Y non vengono interpolate o cambiate. Con soglia positiva si accetta deliberatamente una differenza X, le altre X originali restano nella sorgente; scegliere una soglia coerente con lo scopo scientifico.

![Tavola 8 — esecuzione Wide con tolleranza esplicita](immagini/08_bundle_tolerance.jpg)

*Tavola 8 (storica).* (1) notifica di completamento; (2) tolleranza 0.081 V; (3) nuovo ID; (4–5) sorgenti C01 e C02. Per i due rami sinistri con 15 punti ciascuno, la differenza X massima misurata è 0.0800337492910117 V. La trasformazione è riuscita con soglia 0.081 V e fallisce correttamente a soglia 0. I due rami sinistro/destro C01 hanno invece 15 e 14 punti: Wide li rifiuta anche prima del confronto della griglia. Non interpretare la soglia dell'esempio come raccomandazione generale per misure di Chua.

## 7. Provenienza, unità e incertezze

Build Family e Long pubblicano le colonne `x`, `y`, `member_id`, `source_dataset_id`, `source_sha256`, `source_row_ordinal`, `source_x_variable_id`, `source_y_variable_id`, `x_unit`, `y_unit`; Build Family aggiunge gli assi dichiarati. Gli ordinali sono zero-based: il primo punto nella sorgente ha ordinale 0. Wide conserva i riferimenti di sorgente e mapping nei metadata e gli ordinali per membro nella tabella. In Long, se le unità delle diverse curve non coincidono, verificare le unità per membro: non si effettua una conversione implicita. In Wide le unità X devono coincidere, ogni Y mantiene la propria unità.

Build Family e Curve Bundle selezionano soltanto X/Y e i campi di famiglia/provenienza; le colonne ausiliarie, comprese eventuali colonne di incertezza, non sono automaticamente propagate. La micropatch 010 distingue i binding statistici validi da quelli applicabili esclusivamente al payload di origine, conservati in `transform.statistical_binding_lineage`. In particolare, la tabella Wide di medie e mediane non deve essere trattata come una nuova analisi statistica completa. Le ricevute originali restano nella sorgente. Non attribuire indipendenza a dati derivati, né interpretare l'assenza di una colonna di incertezza come incertezza zero. Se occorre una particolare propagazione, mantenerne separatamente il Dataset originale e usare una procedura scientifica esplicita.

## 8. Messaggi e limiti

| Situazione | Comportamento e intervento |
|---|---|
| Duplicate family coordinate combination | Assegnare una coppia diversa a ogni membro. |
| Incomplete rectangular two-dimensional family | Completare la griglia delle coppie o usare un solo asse/Long, se scientificamente appropriato. |
| Dataset ID already exists | Scegliere un ID nuovo. Il risultato esistente non è sovrascritto. |
| Wide X coordinates do not match; interpolation is not performed | Non aumentare arbitrariamente la tolleranza: verificare le coordinate o scegliere Long. |
| Wide curves have different point counts | Long consente conteggi diversi; per Wide servono griglie realmente compatibili. |
| Publication commit failure: Statistical binding references missing Variable ID | Bug 244 della P012 senza correzione MP010; ripetere dopo avere applicato la micropatch correttiva. Non eliminare manualmente i metadata per forzare l'output. |
| Missing plugin dependencies: core.dataset_transform missing | Bug 245, diagnostica corretta da MP011. Non confondere questa segnalazione con l'assenza di un vero plugin. |

In questa fase non sono disponibili anteprima non distruttiva, selettori dinamici delle variabili per ogni ruolo e propagazione automatica delle colonne ausiliarie nelle operazioni che effettuano la proiezione X/Y. Subset Rows espone i predicati tabellari descritti nel capitolo 13; non dispone ancora di una composizione arbitraria di gruppi AND/OR. Le tavole 1–8 mostrano la versione 0.2.0 (le funzioni descritte rimangono disponibili in 0.3.0); le tavole 9–10 mostrano la versione 0.3.0 e le tavole 11–13 la versione 0.4.0 con micropatch 012, le tavole 14–17 la versione 0.5.0, le tavole 18–20 la versione 0.6.0 le tavole 21–27 la versione 0.7.0 e le tavole 28–32 la versione 0.8.0 e le tavole 33–38 la versione 0.9.0 e le tavole 39–41 la versione 0.10.0 e le tavole 42–45 la versione 0.11.0 e le tavole 46–49 la versione 0.12.0 e le tavole 50–53 la versione 0.13.0 e le tavole 54–57 la versione 0.14.0 e le tavole 58–65 la versione 0.15.0 e le tavole 66–69 la versione 0.16.0 e le tavole 70–75 la versione 0.17.0 e le tavole 76–80 la versione 0.18.0; le tavole 81–83 documentano il catalogo degli strumenti esistenti, verificato nell’inventario step 19; le tavole 84–88 mostrano Baseline Correction nella versione 0.19.0; le tavole 89–92 mostrano Logarithmic Variables nella versione 0.20.0; le tavole 93–94 la micropatch 013, le tavole 95–101 Smooth Curve nella versione 0.21.0; le tavole 102–105 Polar Coordinates nella versione 0.22.0; le tavole 106–110 Resample Grid nella versione 0.23.0; le tavole 111–116 Align by Coordinate / Time nella versione 0.24.0; le tavole 117–122 Add Identifiers nella versione 0.25.0; le tavole 123–124 mostrano la modalità indice isolato della versione 0.26.0; le tavole 125–128 illustrano Lag / Lead Columns della versione 0.27.0; le tavole 129–134 documentano Missing Values della versione 0.28.0; le tavole 135–139 documentano Duplicate Rows della versione 0.29.0; le tavole 140–143 documentano Group Rows della versione 0.30.0; le tavole 144–147 documentano Grouped Aggregation della versione 0.31.0; le tavole 148–151 documentano Pivot Long to Wide della versione 0.32.0; le tavole 152–156 documentano Pivot Wide to Long della versione 0.33.0; le tavole 157–163 documentano Split by Intervals della versione 0.34.0; le tavole 164–167 documentano Transpose Matrix/Table della versione 0.35.0. La documentazione viene estesa progressivamente. Nessuna procedura richiede che l'utente scriva script.


## 9. Extract Family Member


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 187 — Extract Family Member, interfaccia attuale](immagini/187_current_extract_family_member.jpg)

*Tavola 187.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.fig2b.calibration_family.manual_example. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Questa operazione, disponibile dalla versione 0.3.0, estrae un singolo membro da una famiglia in formato long che contiene la variabile `member_id`. Il risultato è un nuovo Dataset `table.generic`. Si conservano l'ordine dei campioni e i valori originali; non si rifà il fitting, non si interpolano le curve e non si modifica la famiglia. Il CORE usa, quando presenti, i descrittori del membro conservati dalla costruzione della famiglia per ripristinare le unità e le proprietà scientifiche X/Y appropriate. Non usare questa operazione su una tabella Wide che non contiene la colonna `member_id`.

### 9.1 Scelta della sorgente e del membro

In **Analysis → Dataset Transform**, impostare **Operation** su `extract_family_member`. In **Dataset sources**, scegliere come `primary` la famiglia da cui estrarre una curva. Non occorre aggiungere altre sorgenti: l'operazione utilizza esclusivamente `primary`. I campi dedicati a Build Family e Curve Bundle rimangono visibili ma non intervengono nell'estrazione, compresa la tabella Ordered curve members. Scorrere, se necessario, fino ai nuovi campi.

![Tavola 9 — Extract Family Member con proiezione delle colonne](immagini/09_extract_projection.jpg)

*Tavola 9 (storica).* (1) Operation; (2) Member ID (Extract Family Member only); (3) Variables to retain (Extract Family Member; semicolon-separated; blank = all); (4) New Dataset ID; (5) Dataset ID della sorgente primaria; (6) Run / recalculate now. I campi inutilizzati delle altre operazioni non determinano il risultato.

**Member ID** è il valore esatto della colonna `member_id`, non il nome del Dataset, non il numero di riga e non necessariamente il valore di un asse di famiglia. Individuare il valore nei dati della famiglia con gli strumenti Dataset di GX-TXT. In una famiglia costruita dal modulo gli ID sono `member1`, `member2`, ecc., secondo l'ordine dei membri in Build Family. Non dedurre il significato scientifico dal numero: verificare le altre colonne (nell'esempio `branch`, `calibration_index`, `source_dataset_id`). Questa versione richiede di riportare l'ID esatto nel campo testuale e consente di selezionare un membro per esecuzione.

### 9.2 Conservare tutte le variabili

Lasciare vuoto **Variables to retain** (valore predefinito). Il CORE mantiene tutte le variabili tabellari abilitate della sorgente, incluse le colonne di famiglia e provenienza. Indicare un ID di uscita nuovo e avviare il modulo attraverso Run, come nel capitolo 4.

![Tavola 10 — Estrazione completa del membro](immagini/10_extract_all.jpg)

*Tavola 10 (storica).* (1) Member ID = `member4`; (2) Variables to retain vuoto; (3) New Dataset ID = `chua.extract.gui03.all`; (4) Dataset primario = `chua.fig2b.calibration_family.manual_example`.

Nell'esempio della famiglia di Chua costruita nel capitolo 3, `member4` rappresenta il ramo destro della calibrazione C02 (`branch=1`, `calibration_index=2`). La prova reale ha pubblicato 14 righe e 12 colonne: confronto esatto dei valori e degli ordinali originali con le righe della famiglia. Le unità canoniche sono V per X e mA per Y. Il Dataset risultante è separato dalla famiglia di 145 punti, che resta invariata.

### 9.3 Conservare soltanto alcune variabili

Per ridurre la tabella, inserire in **Variables to retain** gli ID canonici delle colonne nell'ordine desiderato, separandoli con punto e virgola. Non è una formula né un linguaggio di programmazione: è una lista di nomi di variabili. Non ripetere gli ID. È possibile omettere il campo `member_id` dall'output: viene usato dal CORE come filtro anche quando non è tra le colonne richieste.

Esempio (tavola 9): membro `member3`, ramo sinistro C02, lista `y;x;source_row_ordinal;source_dataset_id`. L'output `chua.extract.gui03.project` è una tabella di 15 righe e quattro colonne, nell'ordine esatto indicato. X e Y mantengono le unità canoniche V e mA. Il risultato è utile quando si vuole una tabella più semplice per una successiva analisi, conservando comunque il collegamento al punto originale.

Se sono necessarie tutte le informazioni di provenienza per riga, lasciare vuota la lista oppure includere esplicitamente le colonne pertinenti: una proiezione non ricrea le colonne che si è scelto di omettere. La provenienza strutturata del nuovo Dataset registra comunque la famiglia sorgente e la ricetta di estrazione.

| Errore | Significato |
|---|---|
| Transform selects no output rows | Il Member ID non è presente; verificare il valore esatto. Non viene creato un Dataset vuoto. |
| Unknown or non-table variable | Una colonna richiesta è inesistente o non tabellare. Correggere gli ID nella lista. |
| Dataset ID already exists | Specificare un nuovo ID di uscita; il risultato precedente è conservato. |
| Duplicate variable IDs in Variables to retain | Ogni ID deve essere elencato una sola volta. |

Le prime tre condizioni sono state provate con la GUI. I due output validi sono stati confrontati con le righe originali della famiglia, comprese le unità, l'ordine dei campioni e la provenienza. Nessuna modifica alle sorgenti.


## 10. Split Family


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 188 — Split Family, interfaccia attuale](immagini/188_current_split_family.jpg)

*Tavola 188.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.fig2b.calibration_family.manual_example. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.4.0. A differenza di Extract Family Member, che pubblica un solo membro per esecuzione e permette di proiettare alcune colonne, **Split Family** pubblica più membri della stessa famiglia in un unico Run. Ogni membro diventa un Dataset `table.generic` distinto; tutte le variabili tabellari abilitate, i valori originali e l'ordine delle righe vengono mantenuti. L'operazione non modifica la famiglia di partenza e non allinea né interpola le curve.

### 10.1 Configurazione

In **Analysis → Dataset Transform**, selezionare **Operation = split_family**. Usare la sola sorgente `primary` e scegliere nel selettore **Dataset ID** la famiglia long contenente la colonna `member_id`. I campi Build Family, Curve Bundle ed Extract Family Member rimangono visibili, ma non intervengono nella trasformazione. Scorrere fino a **Member-to-output mapping (Split Family only)**.

![Tavola 11 — selezione Split Family e riquadro di configurazione](immagini/11_split_operation.jpg)

*Tavola 11 (storica).* (1) Operation; (2) Run / recalculate now; (3) riquadro Member-to-output mapping. Le opzioni delle altre trasformazioni non vengono utilizzate.

![Tavola 12 — scelta di tre membri e dei rispettivi Dataset di uscita](immagini/12_split_mapping.jpg)

*Tavola 12 (storica).* (1) Member ID; (2) New Dataset ID del singolo membro; (3) + Add; (4) Remove; (5) New Dataset ID globale (ignorato in Split Family); (6) Dataset ID della sorgente primaria.

Per ogni membro da estrarre aggiungere una riga con **+ Add**. In **Member ID** riportare il valore esatto della colonna `member_id` della famiglia (non il numero della riga). In **New Dataset ID** inserire un nome nuovo e distinto per il Dataset risultante. **Remove** rimuove una riga dalla configurazione, non un Dataset. Entrambi i campi sono necessari per ogni riga utilizzata. Una riga interamente vuota è ignorata; una riga compilata solo in parte è rifiutata. Gli ID dei membri e delle destinazioni non devono ripetersi. Il campo esterno **New Dataset ID (single-output operations only)** si usa per le operazioni a un solo risultato, non per Split Family: può rimanere vuoto.

Per separare soltanto un sottoinsieme, indicare esclusivamente i membri desiderati. Non esiste in questa versione un comando automatico Select all: la tabella rende esplicita la corrispondenza tra ogni membro e la sua destinazione. È possibile indicare anche un unico membro, mantenendo tutte le colonne. Per proiezioni di colonne usare Extract Family Member.

### 10.2 Esempio: separare le calibrazioni di Chua

Utilizzare la famiglia `chua.fig2b.calibration_family.manual_example` costruita nel capitolo 3. La prima prova ha scelto `member3`, `member4` e `member9`, assegnando rispettivamente gli ID `chua.split.gui04.member3`, `chua.split.gui04.member4`, `chua.split.gui04.member9` (tavola 12). Il Run ha pubblicato tre Dataset di 15, 14 e 15 righe: 44 punti complessivi, senza variazioni di X/Y, unità o provenienza.

Per separare l'intera famiglia, aggiungere tutte le dieci righe mostrate nella tavola 13. Il nome di ogni risultato può essere scelto liberamente, purché rispetti le regole degli ID e non esista già. Nell'esempio si usa `chua.split.full04.member1` fino a `chua.split.full04.member10`.

![Tavola 13 — mappa completa dei dieci membri](immagini/13_split_full.jpg)

*Tavola 13 (storica).* (1) elenco degli ID dei membri; (2) destinazioni distinte; (3) + Add; (4) campo globale non utilizzato; (5) famiglia sorgente.

Selezionare **Run / recalculate now**, quindi **Run → Run enabled analyses**. Il test GUI ha prodotto dieci Dataset, 15 punti per ciascun ramo sinistro e 14 per ciascun ramo destro, per un totale di 145 punti. Tutti i 10 risultati conservano le 12 colonne della famiglia e le unità canoniche X=V, Y=mA. Nel report `transform_report.txt` si trovano la corrispondenza membro–destinazione, il numero di righe di ciascun risultato e il totale. I risultati sono registrati nel ramo `module → analysis.dataset_transform` del catalogo Dataset, disponibili alle analisi compatibili. Se si ripete l'esempio in una Sessione che contiene già questi risultati, assegnare nuovi ID.

### 10.3 Pubblicazione atomica e messaggi

La pubblicazione dei membri richiesti è un'unica transazione del CORE: se un membro o una destinazione non è valido, nessuna nuova uscita della stessa operazione deve rimanere disponibile. Non eseguire Run separati per ciascuna riga per cercare di correggere un errore della transazione.

| Messaggio | Intervento |
|---|---|
| Dataset ID already exists | Una destinazione è già presente. Sostituire il suo ID con uno nuovo; i risultati preesistenti non vengono sovrascritti. |
| Requested split family member is absent | Controllare il valore esatto nella colonna member_id. |
| Duplicate Split Family Member ID | Lasciare una sola riga per ciascun membro. |
| Duplicate Split Family output Dataset ID | Assegnare una destinazione diversa a ogni riga. |
| Each Split Family row requires both Member ID and New Dataset ID | Completare entrambi i campi o eliminare la riga. |
| Add at least one complete Split Family mapping row | Inserire almeno una coppia valida. |

Le prime quattro condizioni sono state riprodotte attraverso Analysis → Run; nessun risultato parziale è stato registrato. È stato inoltre verificato in un test mirato del CORE, separato dal percorso utente, il rollback dopo una prima materializzazione riuscita e un errore controllato al secondo membro. Non è stato svolto un test di recupero dopo un'interruzione di corrente. Le verifiche scientifiche riguardano famiglie con unità X/Y comuni; per famiglie eterogenee controllare sempre lo schema e le colonne `x_unit`, `y_unit` dei singoli risultati. Il modulo non effettua conversioni di unità implicite.

La micropatch locale 012 corregge la leggibilità delle tabelle di configurazione nella GUI: il testo di aiuto ora va a capo senza comprimere la colonna Member ID. Le tavole di questo capitolo sono state acquisite dopo la correzione.


## 11. Concatenate Rows


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 189 — Concatenate Rows, interfaccia attuale](immagini/189_current_concat_rows.jpg)

*Tavola 189.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.split.full04.member4; source2: chua.split.full04.member3; source3: chua.split.full04.member9. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.5.0. **Concatenate Rows** (`concat_rows`) accoda verticalmente le righe di due o più Dataset canonici. La sequenza è quella delle sorgenti nella tabella **Dataset sources**: prima tutte le righe di `primary`, poi quelle della seconda sorgente e così via. All'interno di ciascuna sorgente viene conservato l'ordine originale. Non è un join per chiave, non è un'unione orizzontale delle colonne, non ordina, non ricampiona, non interpola e non elimina i duplicati. La scelta ripetuta dello stesso Dataset duplica deliberatamente le sue righe: non equivale a una nuova misura indipendente.

### 11.1 Impostazione e sorgenti

In **Analysis → Dataset Transform**, selezionare **Operation = concat_rows**. Selezionare **Run / recalculate now**. Le opzioni di Build Family, Curve Bundle, Extract Family Member e Split Family restano visibili ma non intervengono nella concatenazione.

![Tavola 14 — Selezione Concatenate Rows](immagini/14_concat_operation.jpg)

*Tavola 14 (storica).* (1) Operation; (2) Run / recalculate now. Scorrere fino ai controlli Concatenate Rows e a Dataset sources.

![Tavola 15 — Concatenazione ordinata di tre sorgenti](immagini/15_concat_ordered.jpg)

*Tavola 15 (storica).* (1) Output contract; (2) Common variables; (3) Append row lineage; (4) Lineage column prefix; (5) New Dataset ID; (6) + Add source; (7) Source ID; (8) Dataset ID; (9) Remove source.

Aggiungere almeno due sorgenti con **+ Add source** e scegliere un Dataset canonico per ciascuna riga. L'ordine della tabella determina l'ordine della concatenazione. **Source ID** identifica il ruolo nella configurazione (per esempio `primary`, `source2`, `source3`), mentre **Dataset ID** identifica il Dataset canonico. **Remove** rimuove un ruolo aggiuntivo dalla configurazione, non cancella il Dataset. Ogni ruolo elencato deve essere associato a una sorgente tabellare valida. La sorgente primaria è obbligatoria. I Dataset ammessi dal modulo sono `table.generic`, `timeseries.table`, `curve_family.table` e `spectrum.table`.

### 11.2 Controlli di concatenazione

| Controllo | Valore iniziale | Significato |
|---|---|---|
| Output contract (Concatenate Rows only) | `same_contract` | Richiede lo stesso contratto per tutte le sorgenti e lo conserva nell'output. Con `table.generic` si richiede esplicitamente una tabella generica, anche se i contratti delle sorgenti differiscono. |
| Common variables (Concat; semicolon-separated; blank = all) | vuoto | Mantiene tutte le variabili tabellari abilitate, nello stesso ordine in ogni sorgente. In alternativa, inserire gli ID canonici distinti delle colonne comuni, separati da punto e virgola, nell'ordine desiderato. |
| Append row lineage (Concatenate Rows only) | `yes` | Aggiunge sei colonne di provenienza per ciascuna riga. Con `no` non si aggiungono tali colonne; la ricetta e le sorgenti restano registrate nella provenienza canonica. |
| Lineage column prefix (Concat; if enabled) | `concat_` | Prefisso dei nomi delle nuove colonne di provenienza. Deve produrre ID validi che non collidono con le colonne già presenti; viene ignorato se Append row lineage = no. |
| New Dataset ID (single-output operations only) | `dataset.family` | ID nuovo del Dataset risultante. Non riutilizzare il valore predefinito se già presente. |

Il CORE verifica che gli schemi delle variabili scelte siano compatibili: stessi ID nell'ordine richiesto, tipi, unità e ruoli scientifici compatibili. Il contratto generico non rende compatibili colonne con proprietà scientifiche diverse. Una proiezione esplicita permette di scegliere soltanto le colonne comuni, ma non cambia i valori, non rinomina le variabili e non converte le unità. Non si può usare una semplice concatenazione per risolvere differenze di calibrazione o unità di misura. La conversione esplicita delle unità è una trasformazione separata.

### 11.3 Esempio: concatenazione con provenienza

Nella tavola 15 sono stati selezionati, in quest'ordine, `chua.split.full04.member4`, `chua.split.full04.member3` e `chua.split.full04.member9`, ottenuti nel capitolo 10. Sono tutti `table.generic`. Lasciare Common variables vuoto, scegliere `same_contract`, Append row lineage = `yes`, prefix = `concat_` e come nuovo ID `chua.concat.gui05.ordered` (se libero).

Passare a **Run → Run enabled analyses**. Il risultato verificato contiene 44 righe (14 + 15 + 15), con tutte le 12 colonne originali e le seguenti sei colonne aggiuntive:

| Nuova colonna | Contenuto |
|---|---|
| `concat_member_id` | Ruolo della sorgente nella mappa (`primary`, `source2` ecc.). |
| `concat_source_dataset_id` | ID del Dataset immediatamente concatenato. |
| `concat_source_sha256` | SHA-256 del payload canonico di quella sorgente. |
| `concat_source_row_ordinal` | Ordinale della riga nella sorgente immediata, a partire da 0. |
| `concat_source_x_variable_id` | Campo previsto dal lineage nativo per una variabile X dichiarata. In questa operazione tabellare non viene dichiarata una X specifica e il campo resta vuoto. |
| `concat_source_y_variable_id` | Analogo campo per Y; vuoto nella concatenazione tabellare. |

Se sono già presenti `source_dataset_id`, `source_sha256` e `source_row_ordinal` (come nell'esempio), queste colonne originali rimangono inalterate. Le nuove colonne registrano un secondo livello di provenienza: il Dataset immediatamente concatenato, non necessariamente il primo Dataset di misura. Nessun dato originale viene sovrascritto. L'output è disponibile nel catalogo Dataset; `transform_report.txt` registra ordine delle sorgenti, numero di righe, contratto, proiezione e opzione di lineage.

### 11.4 Ricostruzione dell'intera famiglia come tabella

![Tavola 16 — Ricostruzione dai dieci Dataset separati](immagini/16_concat_full.jpg)

*Tavola 16 (storica).* (1) Append row lineage = no; (2) ID del nuovo Dataset; (3) elenco delle dieci sorgenti nell'ordine corretto.

Selezionare `chua.split.full04.member1` fino a `chua.split.full04.member10` nell'ordine numerico, senza ordinamento alfabetico degli ID. Lasciare vuoto Common variables, mantenere `same_contract`, impostare Append row lineage = `no` e scegliere `chua.concat.gui05.reconstructed`. Le 145 righe e le 12 colonne sono risultate identiche alla famiglia `chua.fig2b.calibration_family.manual_example`, compreso l'ordine e la provenienza originaria. Le unità X e Y restano V e mA. Il risultato è però `table.generic`, cioè il contratto dei dieci Dataset separati: ricostruire gli stessi valori tabellari non equivale a rigenerare il contratto strutturato `curve_family.table` o tutti i relativi descrittori di famiglia. Per costruire una nuova famiglia strutturata usare Build Family.

### 11.5 Contratti differenti e proiezione comune

![Tavola 17 — Contratto generico e selezione ordinata di quattro variabili](immagini/17_concat_mixed.jpg)

*Tavola 17 (storica).* (1) Output contract = table.generic; (2) Common variables; (3) Append row lineage; (4) prefisso mixed_; (5) ID del risultato; (6) sorgenti con contratti diversi.

La famiglia `chua.fig2b.calibration_family.manual_example` ha contratto `curve_family.table`, mentre `chua.split.full04.member4` ha contratto `table.generic`. Con `same_contract` la concatenazione viene rifiutata. Per mostrare l'uso esplicito del contratto generico, scegliere `table.generic` e inserire `y;x;member_id;source_row_ordinal` in Common variables. Con Append row lineage = `yes`, prefix = `mixed_` e nuovo ID `chua.concat.gui05.mixed`, il risultato collaudato contiene 159 righe (145 + 14) e dieci colonne (quattro richieste e sei di lineage). L'ordine delle quattro colonne è quello della lista e X/Y mantengono le unità originali. La scelta ripete intenzionalmente le 14 righe del membro già contenute nella famiglia: è un test strutturale, non una raccolta di nuove osservazioni.

### 11.6 Validazione e limiti

| Messaggio | Intervento |
|---|---|
| Concatenate Rows requires at least two Dataset sources | Aggiungere una seconda sorgente. |
| Concat contracts differ; explicitly request table.generic | Usare contratti uguali oppure scegliere esplicitamente un output generico, se scientificamente appropriato. |
| Concat sources have different ordered variables | Controllare le colonne e il loro ordine; scegliere esplicitamente un insieme comune compatibile. |
| Concat incompatibility: x semantic_role | La variabile X ha un ruolo semantico differente fra le sorgenti. Non forzare l'unione senza verificarne il significato scientifico. |
| Generated lineage columns collide; choose an explicit lineage_prefix | Scegliere un prefisso nuovo che non sovrascriva le colonne già presenti. |
| Dataset ID already exists | Specificare un ID nuovo. Il risultato precedente non è sovrascritto. |

Tutti e sei i rifiuti sono stati verificati con Analysis → Run. Nessun nuovo Dataset invalido è stato registrato. È stato inoltre verificato il mantenimento del contratto `curve_family.table` con una concatenazione deliberatamente ripetuta di una sorgente (58 righe). Questa operazione non garantisce di rendere univoci gli ID dei membri di famiglie differenti: controllare il significato delle identità prima di usare l'output in analisi di famiglia. Le prove positive hanno unità X/Y comuni; non sono stati collaudati tutti i tipi di dato, le sorgenti HDF5 o un caso dedicato di unità incompatibili. Il modulo non effettua conversioni implicite né propaga autonomamente le incertezze. La regressione Split Family dopo l'aggiunta di Concatenate Rows ha restituito 29 righe esatte in due Dataset.


## 12. Project Variables


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 190 — Project Variables, interfaccia attuale](immagini/190_current_project_variables.jpg)

*Tavola 190.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.fig2b.calibration_family.manual_example. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.6.0. `project_variables` seleziona e dispone nell'ordine richiesto le colonne di un unico Dataset canonico, mantenendo tutte le righe originali e il loro ordine. Il risultato è sempre `table.generic`: una scelta esplicita che evita di presentare una proiezione parziale come se conservasse necessariamente tutti i requisiti strutturali del contratto sorgente. Nessuna interpolazione, filtraggio delle righe, rinomina, conversione di unità o modifica dei valori. Per selezionare le righe usare le operazioni dedicate quando disponibili.

**Normalizzazione dello zero con segno.** La proiezione ordinaria può rappresentare un valore IEEE 754 -0.0 come +0.0 nel Dataset derivato. I due valori sono numericamente uguali e indistinguibili nella normale rappresentazione grafica. Project Variables conserva l'uguaglianza numerica, non garantisce l'identità bit per bit della rappresentazione floating-point. Il segno dello zero può tuttavia essere significativo per operazioni come il reciproco o atan2: se necessario, usare il Dataset sorgente non modificato o un percorso con conservazione esplicitamente garantita. Questa precisazione riguarda la proiezione ordinaria e non introduce alcuna normalizzazione nelle altre trasformazioni.

![Tavola 18 — Selezione Project Variables](immagini/18_project_operation.jpg)

*Tavola 18 (storica).* (1) Operation = `project_variables`; (2) Run / recalculate now.

### 12.1 Impostazione

Selezionare **Operation = project_variables** e **Run / recalculate now**. Scorrere fino a **Variables to retain (Project Variables; semicolon-separated)**. Le opzioni delle altre trasformazioni rimangono visibili ma non sono utilizzate. In **Dataset sources**, scegliere il Dataset nel ruolo `primary`; questa operazione non combina sorgenti aggiuntive, che vanno rimosse dalla configurazione se non servono.

![Tavola 19 — Proiezione ordinata della famiglia di Chua](immagini/19_project_family.jpg)

*Tavola 19 (storica).* (1) elenco ordinato delle variabili da conservare; (2) ID nuovo del risultato; (3) Dataset sorgente primario.

Il campo **Variables to retain** contiene gli ID canonici delle variabili, separati da punto e virgola. Non è una formula né uno script. Per esempio `y;x;source_row_ordinal;source_dataset_id` richiede quattro colonne nell'ordine indicato. Gli ID devono esistere nella sorgente, essere distinti e identificare variabili tabellari abilitate. Il campo vuoto viene rifiutato, non interpretato come una copia integrale. Per conservare tutte le variabili elencarle esplicitamente; non sono ammessi separatori senza un ID. Leggere gli ID nel Dataset di partenza. In questa versione il campo è testuale: la selezione grafica multipla delle variabili sarà oggetto di miglioramento dell'interfaccia.

Inserire un **New Dataset ID (single-output operations only)** nuovo e avviare **Run → Run enabled analyses**. Il CORE conserva i valori, dtype, unità e ruoli semantici delle colonne selezionate. Le relazioni di coordinata verso variabili mantenute possono essere conservate; quelle verso variabili escluse non devono essere presentate come riferimenti attivi. La ricetta e la sorgente sono registrate nella provenienza canonica. Le colonne di provenienza per riga sono conservate soltanto se selezionate; la proiezione non crea nuove colonne.

### 12.2 Esempio: tabella ridotta di Chua

Sorgente `chua.fig2b.calibration_family.manual_example` (famiglia del capitolo 3), elenco `y;x;source_row_ordinal;source_dataset_id`, output `chua.project.gui06.family`. Il collaudo ha prodotto 145 righe e quattro colonne, nello stesso ordine della lista. I valori sono esattamente quelli delle righe di origine; X resta in V, Y in mA. Non vengono ricalcolati i punti. Le altre otto colonne non figurano nell'output e rimangono disponibili nella famiglia sorgente.

### 12.3 Proiezione di un risultato statistico

![Tavola 20 — Proiezione di un profilo statistico](immagini/20_project_profile.jpg)

*Tavola 20 (storica).* (1) `parameter;y_mean`; (2) nuovo ID; (3) profilo di Replicate Curve Analysis.

Sorgente `replicate.Chua_Fig2b_left_calibration.profile`, elenco `parameter;y_mean`, output `chua.project.gui06.profile_partial`. Le 200 righe sono identiche alle corrispondenti due colonne della sorgente. Le altre variabili, comprese quelle necessarie per l'interpretazione statistica completa, non sono più presenti. Con la micropatch 010, i binding statistici non applicabili all'output ridotto restano conservati come provenienza storica (`transform.statistical_binding_lineage`), non come binding attivi di una nuova analisi completa. Il Dataset originario conserva i propri binding attivi. Non interpretare il profilo ridotto come una misura a incertezza zero.

È stata verificata anche una proiezione esplicita delle 40 colonne del medesimo profilo (output `chua.project.gui06.profile_full`): 200 righe, tutti i valori e lo schema scientifico confrontati. In questo caso i binding statistici ancora applicabili sono mantenuti e risigillati sul payload canonico del risultato, conservando la provenienza del binding originario. Nessuna nuova statistica viene calcolata dalla proiezione.

### 12.4 Errori e limiti

| Messaggio | Intervento |
|---|---|
| Missing required configuration config.project_variables | Specificare almeno una variabile. |
| Duplicate variable IDs in Variables to retain | Eliminare le ripetizioni dall'elenco. |
| Unknown or non-table variable | Verificare gli ID canonici e la disponibilità delle variabili tabellari. |
| Dataset ID already exists | Specificare un nuovo ID, senza sovrascrivere il risultato precedente. |

I quattro casi sono stati riprodotti in Analysis → Run: i risultati invalidi non sono stati registrati e la sorgente non è cambiata. Il report `transform_report.txt` indica l'ID sorgente, l'ID di output, il numero di righe e di variabili e l'elenco ordinato. Verifiche svolte su Dataset CSV e sui binding statistici del profilo Chua; non si tratta di una validazione globale di tutti i tipi di dato, coordinate implicite o backend HDF5. La rinomina delle colonne sarà trattata con l'operazione Rename/Reorder dedicata.


## 13. Subset Rows


**Configurazione nell’interfaccia 0.38.0 — slice.**

![Tavola 191 — Subset Rows — slice, interfaccia attuale](immagini/191_current_subset_rows.jpg)

*Tavola 191.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.fig2b.calibration_family.manual_example. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


**Configurazione nell’interfaccia 0.38.0 — keep_filters.**

![Tavola 192 — Subset Rows — keep_filters, interfaccia attuale](immagini/192_current_subset_filters.jpg)

*Tavola 192.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.fig2b.calibration_family.manual_example. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.7.0. `subset_rows` seleziona righe complete di un Dataset canonico, mantenendo l'ordine originale, tutte le variabili tabellari abilitate e i loro valori. Il risultato è sempre `table.generic`: un sottoinsieme non è necessariamente una famiglia rettangolare completa o una serie temporale con griglia regolare. Non si modificano i valori, non si interpolano i punti, non si ordinano le righe e non si alterano le sorgenti. L'operazione non elimina colonne: per questo si usa Project Variables.

![Tavola 21 — Selezione Subset Rows](immagini/21_subset_operation.jpg)

*Tavola 21 (storica).* (1) Operation = `subset_rows`; (2) Run / recalculate now.

### 13.1 Impostazione e modalità

Selezionare **Operation = subset_rows**. Scorrere fino ai controlli Subset Rows e selezionare la sorgente `primary` in **Dataset sources**. Le eventuali sorgenti aggiuntive e i controlli delle altre operazioni non partecipano alla selezione. Le cinque modalità di **Row selection mode (Subset Rows only)** sono alternative: ogni modalità usa soltanto i propri campi, oltre alle opzioni comuni di provenienza e all'ID di output.

| Modalità | Campi utilizzati | Comportamento |
|---|---|---|
| `slice` (default) | Start row, Row count | Intervallo contiguo di righe. |
| `keep_indices` | Row indices | Conserva esattamente le righe indicate. |
| `exclude_indices` | Row indices | Conserva tutte le righe tranne quelle indicate. |
| `keep_filters` | Row predicates | Conserva le righe che soddisfano tutte le condizioni (AND). |
| `exclude_filters` | Row predicates | Esclude le righe che soddisfano tutte le condizioni; conserva il complemento dell'AND. |

I campi delle modalità non selezionate rimangono visibili ma non vengono applicati. Impostare un **New Dataset ID (single-output operations only)** nuovo e avviare **Run → Run enabled analyses**. Il risultato viene registrato soltanto se la trasformazione è valida e seleziona almeno una riga.

### 13.2 Intervallo di righe (slice)

![Tavola 22 — Intervallo di otto righe](immagini/22_subset_slice.jpg)

*Tavola 22 (storica).* (1) Row selection mode; (2) Start row; (3) Row count; (4) Append row lineage; (5) Lineage prefix; (6) New Dataset ID; (7) sorgente primaria.

**Start row (Subset slice; zero-based)** indica l'ordinale della prima riga della sorgente immediata, a partire da zero. **Row count (Subset slice; -1 = to end)** indica il numero di righe: deve essere positivo oppure -1 (fino alla fine). Il conteggio zero non è ammesso. Se si raggiunge la fine del Dataset prima del conteggio richiesto, il CORE non crea righe artificiali; una selezione senza righe è rifiutata. I default 0 e -1 conservano tutte le righe. Non confondere gli ordinali con il valore di una colonna X o con il numero visualizzato da una tabella che usa una numerazione a partire da uno.

Esempio collaudato: `chua.fig2b.calibration_family.manual_example` (145 righe), Start row = 12, Row count = 8, Append row lineage = yes, prefisso `subset_`, output `chua.subset.gui07.slice`. Sono pubblicate esattamente le righe con ordinali da 12 a 19 inclusi, ovvero dalla tredicesima alla ventesima riga. I valori e il loro ordine sono stati confrontati con la sorgente.

### 13.3 Selezione ed esclusione per indice

![Tavola 23 — Elenco esplicito di quattro ordinali](immagini/23_subset_indices.jpg)

*Tavola 23 (storica).* (1) keep_indices; (2) Row indices = `144;0;15;14`; (3) Append row lineage; (4) ID di output; (5) sorgente primaria.

In **Row indices (Subset indices; zero-based; semicolon-separated)** inserire una lista non vuota di interi non negativi distinti, separati da punto e virgola. Gli ordinali devono esistere nella sorgente. Non sono intervalli né ID di membri. Gli ordinali selezionati vengono sempre restituiti nell'ordine originario delle righe, non nell'ordine di digitazione. Per la famiglia di 145 punti, gli ordinali ammessi vanno da 0 a 144.

- Con `keep_indices`, lista `144;0;15;14`, il risultato collaudato `chua.subset.gui07.keep_indices` contiene 4 righe, nell'ordine 0, 14, 15, 144, con lineage aggiuntivo.
- Con `exclude_indices` e la stessa lista, il risultato `chua.subset.gui07.exclude_indices` contiene le altre 141 righe, nell'ordine originale. Nel test Append row lineage = no: restano le 12 colonne originali.

### 13.4 Predicati tabellari

![Tavola 24 — Filtro AND numerico](immagini/24_subset_filters.jpg)

*Tavola 24 (storica).* (1) keep_filters; (2) Variable ID; (3) Predicate; (4) Value / lower / set; (5) Upper (range only); (6) + Add; (7) Remove; (8) Append row lineage; (9) nuovo ID; (10) sorgente.

Nelle modalità `keep_filters` e `exclude_filters`, compilare almeno una riga della tabella **Row predicates (Subset filters; all conditions AND)**. Usare **+ Add** per aggiungere una condizione; **Remove** rimuove la condizione dalla configurazione, non dal Dataset. Le righe completamente vuote (predicato predefinito `exact_equal`) sono ignorate. Ogni riga attiva deve avere il proprio **Variable ID** canonico, scritto esattamente come nel Dataset, e un **Predicate**. La GUI usa una tendina per il predicato e campi testuali per identificativo e operandi; non richiede codice. Tutte le condizioni sono combinate con AND, anche quando si ripete la stessa variabile.

| Predicate | Significato | Value / lower / set | Upper |
|---|---|---|---|
| `exact_equal` | Uguaglianza esatta, numerica o testuale | valore | vuoto |
| `not_equal` | Diverso dal valore, numerico o testuale | valore | vuoto |
| `less_than` | Numericamente minore | soglia | vuoto |
| `less_equal` | Numericamente minore o uguale | soglia | vuoto |
| `greater_than` | Numericamente maggiore | soglia | vuoto |
| `greater_equal` | Numericamente maggiore o uguale | soglia | vuoto |
| `between_inclusive` | Intervallo numerico, estremi inclusi | limite inferiore | limite superiore |
| `in_set` | Appartenenza a un insieme, numerico o testuale | valori distinti o ripetuti separati da `;` | vuoto |
| `contains` | Il testo contiene la sottostringa | testo non vuoto | vuoto |
| `like` | Corrispondenza testuale: `%` = qualsiasi sequenza, `_` = un carattere; resto letterale | pattern non vuoto | vuoto |
| `is_finite` | Valore numerico finito | vuoto | vuoto |
| `is_nonfinite` | Valore numerico non finito | vuoto | vuoto |

Gli operandi numerici devono essere finiti e reali, nelle unità effettive della variabile sorgente (punto come separatore decimale). Per dati booleani usare 0 o 1. Non viene effettuata una conversione di unità. Le condizioni di uguaglianza numerica sono esatte, non utilizzano una tolleranza; per una banda di accettazione usare `between_inclusive`. Le condizioni testuali distinguono maiuscole e minuscole. Il campo di testo viene letto senza spazi esterni; non è un editor di espressioni regolari. L'insieme `in_set` è un elenco di valori non vuoti, non un'espressione. Per confronti numerici ordinari, il CORE non considera soddisfatta la condizione da un valore non finito, nemmeno `not_equal`. Per individuarlo usare `is_nonfinite`. La selezione complementare esclude soltanto le righe che soddisfano l'intero AND; può quindi conservare valori non finiti che non soddisfano un predicato numerico ordinario.

### 13.5 Esempio: selezionare un tratto della caratteristica di Chua

Sorgente `chua.fig2b.calibration_family.manual_example`. Impostare due righe:

| Variable ID | Predicate | Value / lower / set | Upper |
|---|---|---:|---:|
| branch | exact_equal | -1 | |
| x | between_inclusive | -10 | 10 |

Il primo filtro seleziona il ramo sinistro, il secondo impone -10 V ≤ X ≤ 10 V. Con `keep_filters`, lineage yes e prefisso `subset_`, output `chua.subset.gui07.keep_filters`, si ottengono 50 righe. Con gli stessi predicati e `exclude_filters`, output `chua.subset.gui07.exclude_filters`, si ottengono 95 righe, cioè il complemento esatto delle 50 precedenti rispetto alle 145 righe iniziali.

![Tavola 25 — Complemento del filtro AND](immagini/25_subset_exclude.jpg)

*Tavola 25 (storica).* (1) exclude_filters; (2) le due condizioni identiche alla tavola 24; (3) ID diverso per il risultato complementare.

Non si escludono separatamente tutte le righe del ramo sinistro e tutte quelle nell'intervallo X. Si escludono soltanto le righe che soddisfano contemporaneamente entrambe le condizioni. Un altro test numerico (45 righe) ha combinato `branch not_equal -1`, `x greater_equal 0`, `x less_than 10`, `y greater_than -20` e `y less_equal 20`.

### 13.6 Esempio: selezione testuale

![Tavola 26 — Appartenenza a insieme, sottostringa e pattern](immagini/26_subset_text.jpg)

*Tavola 26 (storica).* (1) keep_filters; (2) in_set; (3) contains; (4) like; (5) nuovo ID.

Nella stessa famiglia, impostare `member_id in_set member3;member4`, `source_dataset_id contains c02` e `member_id like member_`. Tutte le condizioni sono soddisfatte soltanto dai due membri richiesti della seconda calibrazione, per 29 righe verificate. L'ultimo `_` del pattern indica un solo carattere e non è un carattere letterale. Il risultato `chua.subset.gui07.text_filters` non rappresenta nuove osservazioni; è una selezione delle righe già presenti.

### 13.7 Esempio: valori finiti e non finiti

![Tavola 27 — Selezione delle righe con incertezza non disponibile](immagini/27_subset_nonfinite.jpg)

*Tavola 27 (storica).* (1) keep_filters; (2) x_sem is_nonfinite; (3) y_mean is_finite; (4) nuovo ID; (5) profilo statistico come sorgente.

Usare `replicate.Chua_Fig2b_left_calibration.profile`, che contiene 200 righe. Configurare `x_sem is_nonfinite` e `y_mean is_finite`, lasciando entrambi gli operandi vuoti per ogni condizione. Le 200 righe del profilo specifico soddisfano le due condizioni; l'output `chua.subset.gui07.nonfinite` contiene 200 righe e 46 colonne (40 originali + 6 di lineage). I valori non finiti originali sono conservati come tali. Il filtro non li sostituisce con zeri né stima l'incertezza mancante. Anche quando il filtro seleziona tutte le righe, la ricetta `subset_rows` viene trattata conservativamente come selezione: con MP010 i binding statistici sorgenti sono mantenuti come provenienza storica, non attiva. Le statistiche originali e i loro metadati restano disponibili nel Dataset sorgente.

### 13.8 Provenienza, schema ed errori

**Append row lineage (Subset Rows only)** = `yes` (default) aggiunge sei colonne di provenienza con prefisso impostato in **Lineage prefix (Subset Rows; if enabled)**, default `subset_`. `subset_source_row_ordinal` è l'ordinale della riga nella sorgente immediata, `subset_source_dataset_id` il suo ID e `subset_source_sha256` il suo SHA-256; `subset_member_id` identifica la sorgente unica della ricetta (`member1`). I campi `subset_source_x_variable_id` e `subset_source_y_variable_id` sono vuoti perché non vengono dichiarati assi specifici in questa trasformazione tabellare. Non confondere `subset_member_id` con il `member_id` della famiglia originale: quest'ultimo resta una colonna sorgente conservata. Con `no` si mantengono le colonne originali senza aggiungerne altre; la provenienza canonica registra comunque la ricetta. Se il prefisso genera ID esistenti, sceglierne uno nuovo. Il report `transform_report.txt` registra modalità, numero di righe, origine, destinazione e ricetta.

| Messaggio | Intervento |
|---|---|
| Selected row is outside the source Dataset | Correggere gli ordinali fuori intervallo. |
| Duplicate row indices | Eliminare le ripetizioni dall'elenco. |
| Lower bound must not exceed upper bound | Correggere l'ordine degli estremi. |
| Transform selects no output rows | Verificare condizioni e dati di origine. Non viene creato un Dataset vuoto. |
| Add at least one active row predicate | Inserire almeno una condizione. |
| Dataset ID already exists | Specificare un nuovo ID. |

Tutti e sei i rifiuti sono stati verificati con Analysis → Run. Nessun risultato invalido è stato registrato. Le otto prove positive hanno verificato tutte e cinque le modalità e i dodici predicati, confronto delle righe selezionate, ordine, dtype, unità, ruoli semantici, provenienza e immutabilità delle sorgenti. I casi riguardano Dataset CSV reali della sessione Chua. Non sono stati verificati tutti i dtype, gli assi impliciti, HDF5 o tutte le rappresentazioni dei dati mancanti; il caso non finito collaudato usa NaN. Le modalità testuali non sono un motore di espressioni arbitrarie, e non sono disponibili gruppi OR generici. Il filtro `in_set` realizza invece la disgiunzione dei valori della singola variabile. Le selezioni grafiche salvate saranno trattate nella verifica del modulo Dataset Extract/Combine Selection.


## 14. Rename/Reorder


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 193 — Rename / Reorder, interfaccia attuale](immagini/193_current_rename_reorder.jpg)

*Tavola 193.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.project.gui06.family. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.8.0. `rename_reorder` modifica gli ID canonici delle variabili, le etichette visualizzate e l'ordine delle colonne di un unico Dataset tabellare. Non modifica valori, unità, ruoli semantici, tipi di dato, numero e ordine delle righe. Conserva tutte le variabili tabellari abilitate; per ometterne alcune usare Project Variables. Il risultato è sempre un nuovo `table.generic`, in modo da non attribuire automaticamente a uno schema rinominato i requisiti strutturali del contratto originale. La sorgente resta invariata.

![Tavola 28 — Selezione Rename/Reorder](immagini/28_rename_operation.jpg)

*Tavola 28 (storica).* (1) Operation = `rename_reorder`; (2) Run / recalculate now.

### 14.1 Configurazione

Selezionare **Operation = rename_reorder** e il Dataset `primary` in **Dataset sources**. Scorrere fino a **Column changes (Rename/Reorder only)**. Le impostazioni delle altre operazioni non partecipano alla trasformazione.

![Tavola 29 — Rinomina e riordinamento contemporanei](immagini/29_rename_mapping.jpg)

*Tavola 29 (storica).* (1) Source ID; (2) New ID; (3) Display label; (4) + Add; (5) Remove; (6) Output order; (7) New Dataset ID; (8) sorgente primaria.

| Campo | Funzione |
|---|---|
| **Source ID** | ID canonico originale della variabile, da leggere nello schema del Dataset sorgente. |
| **New ID** | Nuovo ID canonico. Vuoto = conserva l'ID originale. |
| **Display label** | Nuova etichetta visualizzata, indipendente dall'ID canonico. Vuoto = conserva l'etichetta originale. |
| **Output order (all final IDs; blank = original order)** | Elenco completo degli ID finali, separati da punto e virgola. Vuoto = conserva l'ordine delle colonne originali, con le eventuali rinomine applicate. |
| **New Dataset ID (single-output operations only)** | ID nuovo del Dataset risultante. Non può essere già presente nella sessione. |

Aggiungere le righe con **+ Add**; **Remove** elimina una modifica dalla configurazione, non una colonna dal Dataset. Le righe completamente vuote vengono ignorate. Ogni riga attiva deve avere un Source ID esistente e almeno uno tra New ID e Display label. Non ripetere lo stesso Source ID. Gli ID finali devono essere univoci e iniziare con una lettera ASCII; possono poi contenere lettere, cifre, `_`, `.` e `-`. Non sono ammessi spazi negli ID. Le etichette visualizzate, invece, possono contenere spazi e indicazioni leggibili. Le unità scientifiche sono campi separati: una nuova etichetta non modifica l'unità né converte i valori.

Le rinomine costituiscono un'unica mappa simultanea. L'ordine eventualmente richiesto deve riferirsi agli **ID finali**, dopo la rinomina, e includere ogni variabile esattamente una volta. Non si può usare una lista di ordine incompleta per eliminare colonne. Una configurazione priva sia di modifiche sia di ordine esplicito è rifiutata. Avviare il modulo mediante **Run → Run enabled analyses**.

### 14.2 Esempio: rinomina, etichette e ordine insieme

Usare come `primary` il Dataset `chua.project.gui06.family` (capitolo 12: 145 righe e quattro colonne). Nell'ordine originale le colonne sono `y`, `x`, `source_row_ordinal`, `source_dataset_id`. Impostare le modifiche della tavola 29:

| Source ID | New ID | Display label |
|---|---|---|
| x | voltage.V | Control voltage |
| y | current_mA | Measured current |

In Output order digitare `voltage.V;current_mA;source_dataset_id;source_row_ordinal`. Impostare `chua.rename.gui08.final` come nuovo ID, se libero, oppure un altro ID univoco. Il risultato verificato contiene tutte le 145 righe originali e quattro colonne, nell'ordine richiesto:

| ID finale | Provenienza | Unità |
|---|---|---|
| voltage.V | x | V |
| current_mA | y | mA |
| source_dataset_id | source_dataset_id | invariata |
| source_row_ordinal | source_row_ordinal | invariata |

Le due colonne numeriche sono state confrontate con la sorgente riga per riga. Anche i riferimenti di provenienza già presenti restano identici. Le etichette risultanti sono state verificate nello schema canonico. Il punto nell'ID `voltage.V` è parte del nome, non un'operazione matematica né una conversione di unità. Il report `transform_report.txt` registra la mappa, le etichette, l'ordine e gli ID di sorgente e destinazione.

### 14.3 Modificare soltanto le etichette

![Tavola 30 — Modifica delle sole etichette](immagini/30_rename_labels.jpg)

*Tavola 30 (storica).* (1) ID sorgente; (2) New ID vuoto; (3) nuove etichette; (4) Output order vuoto; (5) ID del risultato; (6) sorgente.

Nella stessa sorgente, inserire due righe per `x` e `y`, lasciando New ID vuoto e indicando `Voltage [V]` e `Current [mA]` come Display label. Lasciare Output order vuoto. Il test `chua.rename.gui08.labels` ha prodotto un Dataset con gli stessi ID, colonne nello stesso ordine e valori identici. Le etichette sono metadati dello schema e non sostituiscono le intestazioni canoniche nel CSV. Questa operazione è utile se si desidera cambiare la presentazione senza invalidare gli ID usati nelle successive configurazioni. Il modo in cui un viewer rappresenta le etichette dipende dal viewer.

### 14.4 Riordinare senza rinominare

![Tavola 31 — Solo riordinamento](immagini/31_rename_reorder.jpg)

*Tavola 31 (storica).* (1) tabella Column changes vuota; (2) elenco completo degli ID nell'ordine desiderato; (3) ID del risultato; (4) sorgente.

Lasciare vuota la tabella delle modifiche e scrivere in Output order `source_dataset_id;source_row_ordinal;x;y`. L'output verificato `chua.rename.gui08.reorder` contiene le stesse quattro colonne, disposte esattamente nell'ordine indicato, con 145 righe immutate. Non viene ordinata la successione dei campioni; Sort Rows è una trasformazione distinta.

È possibile anche scambiare contemporaneamente gli ID. Il collaudo ha usato due righe `x → y` e `y → x`, senza cambiare l'ordine o le etichette. Il risultato `chua.rename.gui08.swap` conserva tutti i valori, trasferendo ogni descrittore insieme alla sua colonna: l'ID `y` identifica ora la colonna originale `x`, in V, e l'ID `x` la colonna originale `y`, in mA. Questo test dimostra l'applicazione simultanea della mappa; non è una raccomandazione di usare nomi ambigui per grandezze fisiche.

### 14.5 Rinomina di un profilo statistico

![Tavola 32 — Rinomina di variabili con binding statistici](immagini/32_rename_profile.jpg)

*Tavola 32 (storica).* (1) ID sorgente delle due medie; (2) nuovi ID; (3) ordine originale conservato; (4) ID del risultato; (5) profilo di Replicate Curve Analysis.

Usare `replicate.Chua_Fig2b_left_calibration.profile`, contenente 200 righe e 40 variabili. Rinominare `x_mean` in `x_center` e `y_mean` in `y_center`, lasciando vuote le nuove etichette e l'ordine. Il risultato collaudato `chua.rename.gui08.profile` mantiene tutti i valori, le unità, il tipo e l'ordine delle 40 colonne; i due ID cambiano senza spostare i dati.

La micropatch MP010 consente al CORE di aggiornare i binding statistici che restano applicabili: due riferimenti alle colonne rinominate sono stati rimappati e i binding attivi sono stati risigillati con lo SHA-256 del nuovo payload. Il binding originario resta nella provenienza storica `transform.statistical_binding_lineage`; i metadati sorgenti sono invariati. Non sono state ricalcolate le statistiche o le incertezze. Il CORE gestisce anche la rimappatura delle relazioni di coordinata degli ID mantenuti, secondo DATASET_TRANSFORM_API_v1: non è stato eseguito un collaudo esaustivo di tutte le possibili coordinate implicite o relazioni tra variabili. La validità dei binding è verificata dal CORE caso per caso.

### 14.6 Errori e limiti

| Messaggio | Intervento |
|---|---|
| Renamed variable IDs collide | Scegliere ID finali distinti, compresi quelli non rinominati. |
| Unknown source table Variable ID | Verificare l'ID canonico originale nello schema sorgente. |
| Duplicate source Variable ID in column changes | Usare una sola riga per variabile. |
| Reorder must contain every final Variable ID exactly once | Correggere la lista usando gli ID finali, senza omissioni o ripetizioni. |
| Invalid new Variable ID | Usare un ID canonico valido, senza spazi. |
| Specify at least one column change or a complete output order | Impostare una modifica o l'ordine completo. |
| Dataset ID already exists | Specificare un nuovo ID. |

Tutti e sette i rifiuti sono stati verificati con Analysis → Run. Nessun risultato invalido è stato registrato, gli output precedenti e le sorgenti sono invariati. Le cinque configurazioni positive distinte hanno superato il confronto dei dati e dello schema. Dopo aver abbreviato le etichette dei campi per leggibilità, il primo esempio è stato ripetuto dalla GUI con risultato identico. È stata superata anche la regressione Subset Rows. I selettori degli ID e l'ordine sono ancora testuali; una futura interfaccia potrà proporre la selezione delle variabili e il riordinamento grafico. Le prove riguardano tabelle CSV; HDF5, variabili disabilitate e tutti i casi di relazioni di coordinata e assi impliciti non sono stati collaudati sistematicamente. Per modificare la sorgente o le unità, non usare una nuova etichetta come sostituto della relativa operazione scientifica.


## 15. Sort Rows


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 194 — Sort Rows, interfaccia attuale](immagini/194_current_sort_rows.jpg)

*Tavola 194.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.fig2b.calibration_family.manual_example. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.9.0. `sort_rows` riordina le righe complete di un Dataset tabellare secondo una o più variabili chiave. Mantiene tutti i valori delle colonne tabellari abilitate, con le loro associazioni originarie: se una riga cambia posizione, tutte le colonne della riga si spostano insieme. Non ordina le colonne indipendentemente, non elimina duplicati, non filtra campioni e non interpola. Il nuovo Dataset è `table.generic`, perché dopo il riordinamento non è garantita la struttura temporale o di famiglia del contratto originale. La sorgente non viene modificata.

![Tavola 33 — Selezione Sort Rows](immagini/33_sort_operation.jpg)

*Tavola 33 (storica).* (1) Operation = `sort_rows`; (2) Run / recalculate now.

### 15.1 Configurazione

Selezionare **Operation = sort_rows** e scegliere in **Dataset sources** il Dataset `primary`. Scorrere fino ai controlli Sort Rows. I campi delle altre operazioni, compreso Output order di Rename/Reorder, non sono utilizzati. Non occorre aggiungere altre sorgenti.

![Tavola 34 — Ordinamento crescente per tensione](immagini/34_sort_ascending.jpg)

*Tavola 34 (storica).* (1) Sort keys; (2) Direction; (3) Append row lineage; (4) Lineage prefix; (5) New Dataset ID; (6) sorgente primaria.

| Campo | Funzione |
|---|---|
| Sort keys (ordered IDs; semicolon-separated) | Una o più variabili canoniche distinte, separate da punto e virgola, nell'ordine di priorità. Non può essere vuoto. |
| Direction (Sort Rows only) | `ascending` (default) o `descending`. La stessa direzione vale per tutte le chiavi. |
| Append row lineage (Sort Rows only) | `yes` (default) aggiunge sei colonne di provenienza; `no` conserva soltanto le colonne originali. |
| Lineage prefix (Sort Rows; if enabled) | Prefisso dei nuovi ID, default `sort_`. Deve evitare collisioni con colonne già presenti; viene ignorato con lineage = no. |
| New Dataset ID (single-output operations only) | ID univoco del nuovo Dataset. |

Il CORE effettua un ordinamento stabile: la prima chiave determina il criterio principale, la seconda distingue le righe a parità della prima e così via. Se tutte le chiavi coincidono, le righe mantengono il loro ordine di provenienza, anche in modalità decrescente. Le chiavi numeriche vengono confrontate come numeri, le stringhe in ordine lessicografico esatto; `member10` precede `member2` in ordine testuale crescente. Non è un ordinamento naturale dei numeri contenuti nei nomi. Le chiavi devono essere variabili tabellari abilitate. Per le chiavi numeriche il CORE richiede valori finiti e non nulli. Il campo Sort keys non è uno script né una formula.

Concludere la configurazione con **Run → Run enabled analyses**. Il report `transform_report.txt` indica sorgente, destinazione, chiavi, direzione, numero di righe e configurazione del lineage.

### 15.2 Ordinamento numerico crescente

Sorgente `chua.fig2b.calibration_family.manual_example` (145 righe). Impostare `x` come Sort keys, Direction = `ascending`, Append row lineage = `yes`, prefix `sort_` e nuovo ID `chua.sort.gui09.asc` (se libero). Il risultato verificato contiene 145 righe, 12 colonne originali e 6 colonne aggiuntive, per un totale di 18. Le tensioni X sono in ordine crescente; Y e ogni altro campo restano associati al campione originale. Nessuna conversione di unità: X resta in V, Y in mA.

### 15.3 Ordinamento decrescente a più chiavi

![Tavola 35 — Ordinamento decrescente per ramo e calibrazione](immagini/35_sort_descending.jpg)

*Tavola 35 (storica).* (1) `branch;calibration_index`; (2) descending; (3) nuovo ID.

Usare la stessa famiglia, Sort keys = `branch;calibration_index`, Direction = `descending`, lineage = yes, prefix `sort_`, output `chua.sort.gui09.desc`. Le 145 righe vengono raggruppate prima per ramo (1 prima di -1), poi per indice di calibrazione (5, 4, 3, 2, 1). I campioni appartenenti alla medesima coppia ramo/calibrazione mantengono esattamente il loro ordine originale. Il collaudo ha confrontato tutte le tuple e gli ordinali e ha verificato dieci gruppi di chiavi uguali. Non viene invertito l'ordine interno di ogni curva: per tale esigenza occorre un'operazione Reverse dedicata.

### 15.4 Chiavi testuali e miste

![Tavola 36 — Ordinamento lessicografico per membro](immagini/36_sort_text.jpg)

*Tavola 36 (storica).* (1) `member_id`; (2) ascending; (3) Append row lineage = no; (4) nuovo ID.

Impostare `member_id`, `ascending` e lineage = no; output `chua.sort.gui09.text`. Il confronto ha confermato 145 righe con le 12 colonne originali e dieci gruppi testuali in ordine lessicografico (`member1`, `member10`, `member2`, ...). L'ordine interno di ogni gruppo è stabile.

![Tavola 37 — Chiave primaria testuale e secondaria numerica](immagini/37_sort_mixed.jpg)

*Tavola 37 (storica).* (1) `member_id;x`; (2) ascending; (3) nuovo ID.

Per ordinare anche i punti di ciascun membro secondo X, impostare `member_id;x`, `ascending`, lineage = yes, prefix `sort_` e output `chua.sort.gui09.mixed`. Il risultato verificato conserva tutte le 145 righe, prima ordinate lessicograficamente per membro, poi numericamente per X all'interno di ciascun membro. Per usare l'ordine numerico delle calibrazioni scegliere invece la variabile numerica `calibration_index`, aggiungendo eventualmente `branch` e `x` nell'ordine di priorità appropriato. La direzione per chiavi diverse non è configurabile separatamente in questa versione.

### 15.5 Ordinamento di un profilo statistico e valori non finiti

![Tavola 38 — Ordinamento del profilo per valore medio di Y](immagini/38_sort_profile.jpg)

*Tavola 38 (storica).* (1) `y_mean`; (2) descending; (3) nuovo ID; (4) profilo statistico sorgente.

Selezionare `replicate.Chua_Fig2b_left_calibration.profile`, Sort keys = `y_mean`, Direction = `descending`, lineage = yes, prefix `sort_` e output `chua.sort.gui09.profile`. Sono state verificate tutte le 200 righe e 46 colonne (40 originali + 6 di lineage), compresi i NaN presenti in colonne diverse dalla chiave. Non viene calcolata una nuova media e i valori non finiti non vengono sostituiti con zeri. Ordinando invece per `x_sem`, che contiene NaN nella sorgente, il CORE rifiuta l'operazione: una chiave numerica non finita non ha un ordine numerico valido per questo contratto. Se necessario, selezionare prima le righe appropriate con Subset Rows, documentando il criterio scientifico.

Il riordinamento può rendere non applicabile la semantica dei binding statistici del Dataset originario. Con MP010 i binding originari sono conservati nel lineage storico `transform.statistical_binding_lineage`; nel profilo ordinato non sono stati mantenuti come binding attivi. Le colonne numeriche e i metadati del profilo sorgente rimangono invariati. Il CORE non ricalcola le statistiche e le incertezze. Per l'analisi di una serie temporale o di una caratteristica con isteresi non ordinare indiscriminatamente per valore: l'ordine di acquisizione o di percorrenza può essere parte essenziale dell'informazione scientifica.

### 15.6 Provenienza e messaggi

Con Append row lineage = yes, le nuove colonne sono `sort_member_id`, `sort_source_dataset_id`, `sort_source_sha256`, `sort_source_row_ordinal`, `sort_source_x_variable_id`, `sort_source_y_variable_id` (prefisso predefinito `sort_`). Gli ordinali sono zero-based e riferiti alla sorgente immediata, non alle nuove posizioni di riga. `sort_member_id` identifica la sorgente unica della ricetta (`member1`), non il membro originale della famiglia; le colonne X/Y di binding restano vuote perché Sort Rows non dichiara coppie di assi. Le colonne di lineage già presenti sono conservate. Con `no` non si aggiungono colonne, ma la ricetta e la sorgente rimangono nella provenienza canonica. Usare un prefisso differente se i nuovi ID collidono con quelli esistenti.

| Messaggio | Intervento |
|---|---|
| Sort keys must be finite/non-null | Verificare i valori delle chiavi numeriche. |
| Sort keys must be distinct nonempty semicolon-separated Variable IDs | Correggere ripetizioni o separatori senza ID. |
| Sort key must be included in the selected complete tuple | Controllare l'ID e che la variabile sia tabellare e abilitata. |
| Missing required configuration config.sort_keys | Specificare almeno una chiave. |
| Generated lineage columns collide; choose an explicit lineage_prefix | Scegliere un prefisso non ancora utilizzato. |
| Dataset ID already exists | Specificare un nuovo ID. |

I sei rifiuti sono stati verificati con Analysis → Run; nessun risultato invalido è stato registrato. Le cinque ricette positive sono state confrontate riga per riga con le sorgenti, verificando colonne, tipi, unità, ruoli semantici, valori, ordinamento stabile e provenienza ove richiesta. È stata superata la regressione Rename/Reorder. Il collaudo riguarda CSV reali, chiavi numeriche e stringhe dei dataset Chua; non è una validazione globale di HDF5, interi a precisione estrema, tutti i caratteri Unicode o assi impliciti. I selettori degli ID sono ancora testuali e tutte le chiavi condividono la stessa direzione.

 
## 16. Reverse Rows


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 195 — Reverse Rows, interfaccia attuale](immagini/195_current_reverse_rows.jpg)

*Tavola 195.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.fig2b.calibration_family.manual_example. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.10.0. Reverse Rows inverte l'ordine delle righe complete, senza ordinare per il valore di una variabile e senza modificare i valori. Le colonne tabellari abilitate si spostano insieme. Il risultato è un nuovo Dataset table.generic; la sorgente resta invariata. L'inversione non converte unità, non interpola e non cambia il segno delle grandezze fisiche.

![Tavola 39 — Selezione Reverse Rows](immagini/39_reverse_operation.jpg)

*Tavola 39 (storica).* (1) Operation = reverse_rows; (2) Run / recalculate now.

### 16.1 Inversione completa

![Tavola 40 — Inversione completa delle righe](immagini/40_reverse_all.jpg)

*Tavola 40 (storica).* (1) Scope = all_rows; (2) Append row lineage; (3) Lineage prefix; (4) New Dataset ID; (5) sorgente primaria.

Selezionare reverse_rows e la sorgente primaria in Dataset sources. I campi delle altre operazioni non partecipano alla trasformazione. Scope = all_rows inverte l'intero ordine: la prima riga diventa l'ultima e viceversa. I due campi per i membri sono ignorati. Append row lineage = yes aggiunge le sei colonne native con prefisso reverse_ (default). Il prefisso deve evitare collisioni. Con no si mantengono le sole colonne sorgenti.

Nell'esempio usare chua.fig2b.calibration_family.manual_example, 145 righe, lineage = yes, ID nuovo chua.reverse.gui10.all. Eseguire Run → Run enabled analyses. Il confronto ha confermato 145 righe invertite, 18 colonne (12 originali e 6 di lineage) e i valori originali esatti, con unità, tipi e ruoli conservati. reverse_source_row_ordinal passa da 144 a 0. Il risultato è una tabella con le righe invertite: non interpretarla automaticamente come una nuova serie temporale acquisita in ordine inverso.

### 16.2 Inversione dei soli membri selezionati

![Tavola 41 — Inversione dei membri member2 e member5](immagini/41_reverse_members.jpg)

*Tavola 41 (storica).* (1) Scope = selected_members; (2) Member identity Variable ID; (3) Member values; (4) ID di output; (5) sorgente.

Scegliere selected_members. Indicare in Member identity Variable ID la colonna che identifica i membri, normalmente member_id. In Member values riportare valori esatti e distinti separati da punto e virgola. Il CORE inverte le righe di ciascun membro richiesto separatamente, occupando le posizioni che quel membro aveva nella tabella. Non raggruppa i membri né sposta quelli non selezionati. Le righe di ogni membro possono essere anche intercalate con altre, secondo il contratto CORE; il collaudo svolto usa una famiglia Chua con membri contigui.

Con la stessa sorgente dell'esempio precedente, impostare member_id e member2;member5, lineage = yes, prefisso reverse_, nuovo ID chua.reverse.gui10.members. Il collaudo GUI ha verificato tutte le 145 tuple e gli ordinali: solo l'ordine dei due membri è invertito e gli altri membri mantengono le rispettive posizioni. Le sei colonne di lineage distinguono la sorgente immediata dal member_id originale: reverse_source_row_ordinal indica l'ordinale originario zero-based, reverse_source_dataset_id e reverse_source_sha256 identificano la sorgente, reverse_member_id identifica la sorgente della ricetta (member1); i campi X/Y di binding sono vuoti perché non sono dichiarati assi specifici.

### 16.3 Doppia inversione e validazione

Per verificare la reversibilità, usare chua.reverse.gui10.all come sorgente, Scope = all_rows, Append row lineage = no e ID nuovo chua.reverse.gui10.twice. Le 145 righe tornano all'ordine della famiglia originale; le sei colonne di provenienza già presenti vengono conservate. Non si aggiungono altre colonne. Il contratto resta table.generic.

Un membro assente genera Requested reverse member is absent. Un ID di destinazione già registrato genera Dataset ID already exists. Entrambi i rifiuti sono stati verificati con Analysis → Run: non è stato registrato un output invalido e il risultato preesistente è rimasto invariato. Il modulo richiede anche una lista non vuota di membri distinti quando la modalità selected_members è attiva. Le verifiche hanno riguardato dataset CSV reali, identità testuali dei membri, schema, ordine e provenance. Non sono state eseguite prove esaustive con identità numeriche, membri intercalati, HDF5, profili statistici o grandi dataset. L'inversione di intervalli sarà trattata con Reverse Range.

 
## 17. Reverse Range


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 196 — Reverse Range, interfaccia attuale](immagini/196_current_reverse_range.jpg)

*Tavola 196.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.fig2b.calibration_family.manual_example. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.11.0. Reverse Range inverte l'ordine delle righe complete all'interno di uno o più intervalli disgiunti, lasciando intatte le altre posizioni. Le variabili di ogni riga si spostano insieme; numero di righe, valori, unità e tipi non cambiano. L'operazione non elimina punti, non interpola, non cambia il segno delle grandezze e non riscrive il Dataset sorgente. Il nuovo Dataset ha contratto table.generic.

![Tavola 42 — Selezione Reverse Range](immagini/42_range_operation.jpg)

*Tavola 42 (storica).* (1) Operation = reverse_range; (2) Run / recalculate now.

### 17.1 Definire gli intervalli

![Tavola 43 — Due intervalli globali disgiunti](immagini/43_range_global.jpg)

*Tavola 43 (storica).* (1) Scope; (2) Append row lineage; (3) Lineage prefix; (4) Start; (5) Count; (6) + Add; (7) Remove; (8) New Dataset ID; (9) Dataset primario.

Selezionare reverse_range, quindi individuare i controlli condivisi Reverse Rows / Range e la tabella Ranges (Reverse Range only). Ogni riga attiva richiede due interi: Start (zero-based), ordinale iniziale a partire da zero, e Count, numero positivo di righe comprese nell'intervallo. Per Start = 12 e Count = 8, si invertono gli ordinali da 12 a 19 inclusi. Count non è l'ordinale finale. Il pulsante + Add aggiunge un intervallo; Remove elimina la relativa riga di configurazione, non dati. Le righe completamente vuote vengono ignorate; quelle compilate solo in parte vengono rifiutate. È necessario specificare almeno un intervallo completo.

Gli intervalli devono essere disgiunti e rientrare nella sorgente. Due intervalli adiacenti sono ammessi; due intervalli sovrapposti vengono rifiutati. Non si tratta di una successione di inversioni sovrapponibili: per questo è prevista Reverse Sequence. Count = 1 indica una singola riga e non ne cambia la posizione.

### 17.2 Inversione globale

Usare la famiglia di Chua chua.fig2b.calibration_family.manual_example (145 righe). Impostare Scope = all_rows e compilare la tabella:

| Start | Count | Ordinali originali inclusi |
|---:|---:|---|
| 12 | 8 | 12–19 |
| 140 | 5 | 140–144 |

Impostare Append row lineage = yes, Lineage prefix = range_ e un ID di destinazione nuovo, ad esempio chua.range.gui11.global. Avviare Run → Run enabled analyses. Il risultato collaudato contiene 145 righe e 18 colonne (12 originali e 6 di provenance). Nei due intervalli gli ordinali di provenienza sono rispettivamente 19…12 e 144…140; fuori da essi restano identici alla posizione originaria. Le 13 righe interessate comprendono la riga centrale del secondo intervallo, che mantiene la posizione: in totale 12 posizioni cambiano. Tutte le tuple sono state confrontate con la sorgente.

### 17.3 Intervalli all'interno di membri selezionati

![Tavola 44 — Due intervalli locali nei membri member2 e member5](immagini/44_range_members.jpg)

*Tavola 44 (storica).* (1) Scope = selected_members; (2) Member identity Variable ID; (3) Member values; (4) Start; (5) Count; (6) New Dataset ID; (7) Dataset primario.

Con selected_members la numerazione degli intervalli riparte da zero all'interno di ciascun membro richiesto, seguendo l'ordine delle sue righe nella sorgente. Non si utilizzano gli ordinali assoluti dell'intera tabella. Ogni intervallo deve rientrare in tutti i membri selezionati. Le righe dei membri non richiesti rimangono nelle loro posizioni.

Nella stessa famiglia Chua impostare Member identity Variable ID = member_id, Member values = member2;member5 e gli intervalli Start/Count 1/4 e 9/5. Usare Append row lineage = yes, prefisso range_, ID chua.range.gui11.members. Il collaudo ha confrontato esattamente tutte le 145 tuple e la provenance: cambiano 16 posizioni, le altre restano invariate. I due membri hanno rispettivamente 14 e 15 righe; l'intervallo 9/5 è valido in entrambi. La richiesta 13/2, invece, supera la lunghezza di member2 e il CORE la rifiuta.

### 17.4 Intervalli adiacenti

![Tavola 45 — Intervalli adiacenti senza nuove colonne di provenance](immagini/45_range_adjacent.jpg)

*Tavola 45 (storica).* (1) Append row lineage = no; (2) Start; (3) Count; (4) New Dataset ID.

Con Scope = all_rows, intervalli 0/3 e 3/2, lineage = no, output chua.range.gui11.adjacent, gli ordinali iniziali risultano 2, 1, 0, 4, 3, 5… . I due intervalli si toccano senza condividere righe e sono quindi validi. Il collaudo ha restituito tutte le 145 righe con le sole 12 colonne originali. Se si attiva il lineage con un prefisso libero, le colonne native aggiuntive consentono di ricostruire gli ordinali originari; quelle di provenance già presenti vengono comunque conservate. La ricetta rimane registrata nei metadati canonici.

### 17.5 Rifiuti e limiti

Il CORE ha correttamente rifiutato i seguenti casi, senza registrare un risultato parziale:

| Configurazione | Messaggio |
|---|---|
| 3/5 e 7/3 | Reverse ranges overlap |
| 142/4 su una tabella di 145 righe | Reverse range is outside member rows |
| 13/2 su member2 e member5 | Reverse range is outside a selected member |

Il modulo controlla inoltre che Start e Count siano interi non negativi, con Count positivo e somma rappresentabile esattamente. Le opzioni di intervallo restano ignorate per Reverse Rows: una regressione GUI con Count = 0 nel campo inattivo ha riprodotto il risultato della versione precedente byte per byte. I campi condivisi Scope e lineage sono stati rietichettati per entrambe le operazioni; la tabella intervalli è stata aggiunta dopo di essi.

Il collaudo riguarda CSV della famiglia Chua con membri contigui e identità testuali. I casi positivi sono stati verificati riga per riga, compresi schema, tipi, unità e provenienza. Non si tratta di una validazione globale di HDF5, membri intercalati o identità numeriche. La scalabilità e le ottimizzazioni delle API CORE su grandi Dataset costituiscono un'attività separata, non misurata in questo step.

 
## 18. Reverse Sequence


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 197 — Reverse Sequence, interfaccia attuale](immagini/197_current_reverse_sequence.jpg)

*Tavola 197.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.fig2b.calibration_family.manual_example. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.12.0. Reverse Sequence applica una successione ordinata di inversioni a intervalli di righe complete del Dataset primario. Ogni passo agisce sulle posizioni risultanti dal passo precedente, non sugli ordinali originari. A differenza di Reverse Range, sono ammessi intervalli sovrapposti e ripetuti. Il CORE esegue la permutazione; il modulo non implementa un algoritmo di inversione alternativo. Tutte le colonne si spostano insieme, senza interpolazione o modifica dei valori; il risultato è un nuovo Dataset table.generic.

![Tavola 46 — Selezione Reverse Sequence](immagini/46_sequence_operation.jpg)

*Tavola 46 (storica).* (1) Operation = reverse_sequence; (2) Run / recalculate now.

### 18.1 Definire una sequenza

![Tavola 47 — Due inversioni sovrapposte, A seguita da B](immagini/47_sequence_overlap.jpg)

*Tavola 47 (storica).* (1) Ranges / ordered steps; (2) Start; (3) Count; (4) + Add; (5) Remove; (6) Append row lineage; (7) Lineage prefix; (8) New Dataset ID; (9) Dataset primario.

Selezionare reverse_sequence e la sorgente primaria. Nella tabella condivisa **Ranges / ordered steps (Range / Sequence)** inserire i passi dall'alto verso il basso. Start è l'indice zero-based della prima posizione corrente, Count è il numero positivo di righe da invertire. Aggiungere i passi con + Add. Remove elimina il relativo passo della configurazione. Il numero di passi ammesso dal CORE è compreso fra 1 e 65.536. Le righe completamente vuote non partecipano alla sequenza; quelle incomplete vengono rifiutate. Ogni intervallo deve rientrare nella lunghezza del Dataset completo.

**Ambito:** Reverse Sequence opera sempre sull'intera sequenza di righe della sorgente primaria. I campi Scope (Reverse Rows / Range), Member identity Variable ID e Member values non sono applicabili e vengono ignorati, anche se contengono impostazioni di una precedente operazione. Non esiste in questa versione una Reverse Sequence locale per membro. Se occorre invertire intervalli disgiunti all'interno di membri, usare Reverse Range.

### 18.2 Sovrapposizione e ordine dei passi

Usare chua.fig2b.calibration_family.manual_example, 145 righe. Configurare Append row lineage = yes, Lineage prefix = sequence_ e New Dataset ID = chua.sequence.gui12.ab (se non esiste già).

| Passo | Start | Count |
|---|---:|---:|
| A | 0 | 5 |
| B | 2 | 5 |

Eseguire Run → Run enabled analyses. Per leggere la permutazione senza confondere i valori delle coordinate con le posizioni, seguire gli ordinali originari delle prime sette righe:

| Stato | Ordinali delle prime sette righe |
|---|---|
| Originale | 0, 1, 2, 3, 4, 5, 6 |
| Dopo A | 4, 3, 2, 1, 0, 5, 6 |
| Dopo B | 4, 3, 6, 5, 0, 1, 2 |

Il secondo passo inverte le posizioni correnti 2–6. Il risultato verificato conserva tutte le 145 tuple con 18 colonne, 12 originali e 6 di provenance. sequence_source_row_ordinal permette di risalire all'ordinale nella sorgente immediata. Le righe dalla posizione 7 alla fine non cambiano. Non si aggiungono misure nuove e non si ricalcolano le incertezze.

![Tavola 48 — Stessi intervalli con ordine B seguito da A](immagini/48_sequence_reordered.jpg)

*Tavola 48 (storica).* (1) primo passo B; (2) secondo passo A; (3) destinazione diversa.

Ripetere dalla sorgente originale scambiando i passi: 2/5, poi 0/5. Usare il nuovo ID chua.sequence.gui12.ba. Gli ordinali iniziali risultano 4, 5, 6, 1, 0, 3, 2: una permutazione differente. Le due ricette sono state collaudate con confronti completi riga per riga. L'ordine della tabella è quindi parte integrante della ricetta, non un semplice ordine di visualizzazione.

### 18.3 Invertire una sequenza già applicata

![Tavola 49 — Ripristino dell'ordine mediante la sequenza inversa](immagini/49_sequence_undo.jpg)

*Tavola 49 (storica).* (1) Append row lineage = no; (2) passo B; (3) passo A; (4) nuovo ID; (5) sorgente = risultato AB.

Ogni singola inversione è la propria inversa. Per annullare una sequenza di inversioni occorre ripetere gli stessi passi in ordine opposto, partendo dal risultato della prima sequenza. Selezionare chua.sequence.gui12.ab come Dataset primario e inserire 2/5 seguito da 0/5. Impostare lineage = no per non aggiungere altre colonne di provenienza; quelle già presenti restano conservate. Nuovo ID chua.sequence.gui12.undo. Il collaudo ha confermato il ripristino esatto delle 145 righe originali e dei relativi ordinali di provenance. Non si modifica né si sovrascrive alcuno dei Dataset precedenti.

### 18.4 Validazione e limiti

Il caso con un solo passo 140/5 ha prodotto le ultime cinque righe nell'ordine 144, 143, 142, 141, 140 e lasciato invariate le altre 140. Con lineage = no l'output conserva le 12 colonne originali. Nel test erano valorizzati intenzionalmente i campi di selezione membro non applicabili: l'operazione ha agito comunque sulla tabella completa come documentato.

| Configurazione | Esito |
|---|---|
| 0/5 seguito da 143/3 in una tabella di 145 righe | Rifiutata dal CORE: Reverse step is outside complete source rows |
| 0/0 | Rifiutata dal modulo: Range Count must be positive |

Nessuno dei due risultati invalidi è stato registrato. È stata verificata anche la regressione di Reverse Range, con risultato identico byte per byte alla versione precedente. Il modulo delega l'intera trasformazione a DATASET_TRANSFORM_API_v1, incluso l'ordine dei passi e il controllo dei limiti. Sono stati collaudati dataset CSV della famiglia Chua, senza test esaustivi di HDF5, massimo numero di passi o dataset di grandi dimensioni; la profilazione prestazionale del CORE resta un'attività separata.

 
## 19. Merge Columns


**Configurazione nell’interfaccia 0.38.0 — row_index.**

![Tavola 198 — Merge Columns — row_index, interfaccia attuale](immagini/198_current_merge_columns.jpg)

*Tavola 198.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.project.gui06.family; source2: chua.rename.gui08.final; source3: chua.fig2b.calibration_family.manual_example. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.13.0. Merge Columns affianca colonne di più Dataset canonici. La modalità row_index affianca le righe per posizione; exact_key le associa mediante uguaglianza esatta di una o più chiavi. Il risultato è sempre un nuovo Dataset table.generic. Non si modificano le sorgenti, non si interpolano dati e non si effettuano conversioni implicite di unità.

![Tavola 50 — Selezione Merge Columns](immagini/50_merge_operation.jpg)

*Tavola 50 (storica).* (1) Operation = merge_columns; (2) Run / recalculate now.

### 19.1 Sorgenti e selezione delle colonne

![Tavola 51 — Mappa delle tre sorgenti per l'affiancamento posizionale](immagini/51_merge_sources.jpg)

*Tavola 51 (storica).* (1) + Add source; (2) Source ID; (3) Dataset ID; (4) New Dataset ID.

Selezionare merge_columns e configurare almeno due Dataset sources. La sorgente primary è la prima; le sorgenti aggiuntive sono identificate dai rispettivi Source ID (nell'esempio source2 e source3). Per exact_key sono necessarie esattamente due sorgenti: la prima è Left e la seconda Right. Il ruolo non è il nome del Dataset.

![Tavola 52 — Selezione delle colonne e modalità row_index](immagini/52_merge_row_index.jpg)

*Tavola 52 (storica).* (1) Mode = row_index; (2) Source role; (3) Variable ID; (4) Output ID; (5) + Add; (6) Remove; (7) New Dataset ID.

Nella tabella **Selected columns and aliases (Merge Columns)**, ogni riga attiva identifica il ruolo sorgente e l'ID canonico originale della variabile. Output ID è facoltativo: vuoto mantiene l'identificativo originale, un valore esplicito rinomina la colonna nella sola destinazione. Una sorgente priva di righe di selezione contribuisce con tutte le proprie colonne tabellari abilitate; non viene esclusa. Le righe completamente vuote vengono ignorate. Per selezionare un sottoinsieme, indicare ogni colonna che deve essere mantenuta. L'ordine finale segue l'ordine delle sorgenti e, all'interno di ciascuna, l'ordine delle variabili selezionate. Gli ID finali devono essere univoci nell'intera tabella. Non sono ammesse selezioni duplicate per ruolo.

### 19.2 Affiancamento per posizione: row_index

Utilizzare questa modalità solo se le righe delle sorgenti hanno già una corrispondenza scientificamente accertata. Il CORE verifica che il numero di righe sia identico, ma l'uguaglianza del conteggio non prova che i campioni appartengano alle stesse osservazioni. Non vengono confrontate automaticamente le coordinate né corrette differenze di griglia.

L'esempio collaudato ricompone sei colonne della famiglia di Chua da tre Dataset derivati con il medesimo ordine di 145 righe:

| Source role | Dataset ID | Variable ID selezionati |
|---|---|---|
| primary | chua.project.gui06.family | x, y |
| source2 | chua.rename.gui08.final | source_dataset_id, source_row_ordinal |
| source3 | chua.fig2b.calibration_family.manual_example | branch, calibration_index |

Impostare Mode = row_index, lasciare vuota la colonna Output ID nelle sei righe di selezione e la tabella Exact key pairs, che è inattiva in questa modalità. Impostare un ID nuovo, per esempio chua.merge.gui13.index, e avviare Run → Run enabled analyses. Il risultato verificato contiene 145 righe × 6 colonne; ogni tupla è esattamente uguale all'affiancamento previsto. Per righe di conteggio diverso il CORE rifiuta l'operazione.

### 19.3 Affiancamento mediante chiavi esatte: exact_key

![Tavola 53 — Corrispondenza mediante chiave composta e alias espliciti](immagini/53_merge_exact.jpg)

*Tavola 53 (storica).* (1) Mode = exact_key; (2) alias delle colonne Right; (3) Exact key pairs; (4) Left Variable ID; (5) Right Variable ID; (6) New Dataset ID.

La modalità exact_key richiede che entrambe le sorgenti abbiano lo stesso insieme completo di chiavi univoche. Le chiavi corrispondenti devono avere tipi e unità compatibili e non possono contenere valori nulli/non finiti. Ogni riga della tabella **Exact key pairs (Merge Columns)** indica i due ID originali delle variabili, prima dell'eventuale rinomina. Le chiavi devono figurare nella selezione delle colonne. Più coppie formano una chiave composta con confronto congiunto. Il CORE preserva l'ordine della sorgente Left, indipendentemente da quello della sorgente Right.

Nel caso verificato, scegliere primary = chua.fig2b.calibration_family.manual_example e source2 = chua.sort.gui09.asc. Il secondo Dataset contiene i medesimi punti in un ordine differente. Impostare queste nove righe:

| Source role | Variable ID | Output ID |
|---|---|---|
| primary | source_dataset_id | (vuoto) |
| primary | source_row_ordinal | (vuoto) |
| primary | x | (vuoto) |
| primary | y | (vuoto) |
| source2 | source_dataset_id | r_dataset |
| source2 | source_row_ordinal | r_ordinal |
| source2 | x | check_x |
| source2 | y | check_y |
| source2 | sort_source_row_ordinal | sorted_origin |

Inserire le coppie source_dataset_id ↔ source_dataset_id e source_row_ordinal ↔ source_row_ordinal in Exact key pairs, usando gli ID sorgente, non gli alias r_dataset e r_ordinal. Impostare Mode = exact_key e New Dataset ID = chua.merge.gui13.exact (se libero).

Il Run ha pubblicato 145 righe × 9 colonne, nell'ordine Left. Il confronto integrale ha verificato che check_x e check_y corrispondono rispettivamente a x e y, che le chiavi Left/Right coincidono e che sorted_origin identifica l'ordinale originario nella famiglia. Le colonne conservano i tipi, le unità e i ruoli scientifici originari. Questo non è un join che conserva soltanto una parte delle righe o accetta chiavi ripetute: per tali necessità è prevista Join by Key.

### 19.4 Provenienza, controlli e limiti

Il CORE registra transform.manifest e transform.effective, comprese le impronte delle sorgenti e le associazioni delle variabili. Merge Columns non aggiunge automaticamente colonne di provenienza per riga: selezionare quelle già presenti nei Dataset, attribuendo alias distinti se necessario. Nel secondo esempio vengono conservati gli ordinali e le identità sorgente già esistenti. Non si attribuisce indipendenza statistica a colonne derivate dagli stessi dati e non si ricalcolano incertezze.

| Configurazione non valida | Esito verificato |
|---|---|
| Conteggi diversi in row_index | Row-index merge requires identical row counts |
| ID finali collidenti | Merge Variable IDs collide |
| Chiave singola non univoca | Duplicate join key |
| Chiavi composte univoche, ma insiemi differenti | Exact-key merge requires complete equal key sets |

Tutti i casi sono stati rifiutati senza registrare output parziali. Sono state verificate le due modalità, inclusi tre input posizionali e due input a chiave composta; valori, ordine, schema e provenienza sono stati controllati. È stata superata la regressione di Reverse Sequence con i nuovi campi Merge inattivi. Il collaudo usa CSV della famiglia Chua: non è una validazione globale di HDF5, ogni dtype, chiavi non finite o grandi Dataset. Non si esegue allineamento approssimato. La profilazione prestazionale del CORE resta separata.

 
## 20. Join by Key


**Configurazione nell’interfaccia 0.38.0 — inner.**

![Tavola 199 — Join by Key — inner, interfaccia attuale](immagini/199_current_join_by_key.jpg)

*Tavola 199.* (1) Category; (2) Operation; parametri e tabella ripetibile; scorrere in basso per la destinazione e Preview result…. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.fig2b.calibration_family.manual_example; source2: chua.split.full04.member3. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.

![Tavola 200 — Join by Key, continuazione](immagini/200_current_join_by_key_continuation.jpg)

*Tavola 200.* Continuazione della stessa configurazione; (3) Preview result… in fondo al riquadro. Le righe mantengono l’ordine originale della ricetta.


Disponibile dalla versione 0.14.0. Join by Key unisce due Dataset canonici attraverso la corrispondenza esatta di una o più chiavi. A differenza di Merge Columns in modalità exact_key, non richiede che gli insiemi di chiavi coincidano completamente. L'output è un nuovo Dataset table.generic; il CORE esegue il join, senza interpolazione, corrispondenze approssimate, conversioni implicite delle unità o modifiche alle sorgenti.

![Tavola 54 — Selezione Join by Key](immagini/54_join_operation.jpg)

*Tavola 54 (storica).* (1) Operation = join_by_key; (2) Run / recalculate now.

### 20.1 Configurazione

Selezionare esattamente due Dataset sources: primary (Left) e una seconda sorgente (Right), ad esempio source2. Le tabelle Selected columns and aliases e Exact key pairs sono condivise con Merge Columns. Il campo Mode (Merge Columns only) resta visibile ma è ignorato da Join by Key: il confronto è sempre per chiavi esatte. Le chiavi sono gli ID originali delle variabili, prima degli alias, e devono essere comprese tra le colonne selezionate. Gli ID di output devono essere univoci. Una sorgente senza righe di selezione contribuisce tutte le proprie colonne tabellari abilitate.

![Tavola 55 — Inner Join con chiave composta](immagini/55_join_inner.jpg)

*Tavola 55 (storica).* (1) Mode, inattivo per Join by Key; (2) Source role; (3) Variable ID; (4) Output ID; (5) Exact key pairs; (6) Left Variable ID; (7) Right Variable ID; (8) Join type; (9) Duplicate key policy.

| Join type | Comportamento |
|---|---|
| inner | Conserva solo le coppie con chiavi coincidenti. |
| left | Conserva tutte le righe Left, anche quelle prive di corrispondenza Right. |

| Duplicate key policy | Comportamento |
|---|---|
| error (predefinita) | Rifiuta chiavi duplicate su uno dei due lati. |
| all | Produce tutte le coppie di righe coincidenti, senza aggregazione. |

Per ogni coppia di chiavi gli ID devono riferirsi a tipi e unità compatibili. Il CORE non ammette chiavi nulle/non finite; non applica tolleranze numeriche. Se una chiave è ripetuta n volte a sinistra e m volte a destra, all produce n × m righe per quella chiave. Questa moltiplicazione va scelta consapevolmente: le coppie risultanti non costituiscono necessariamente osservazioni indipendenti. L'ordine di output segue Left e, per ogni riga Left, l'ordine Right. In left/all una riga senza corrispondenze è mantenuta una volta.

### 20.2 Inner Join: identificare le righe di un membro

Configurare primary = chua.fig2b.calibration_family.manual_example (145 righe) e source2 = chua.split.full04.member3 (15 righe). Usare le seguenti selezioni e alias:

| Source role | Variable ID | Output ID |
|---|---|---|
| primary | source_dataset_id | (vuoto) |
| primary | source_row_ordinal | (vuoto) |
| primary | x | (vuoto) |
| primary | y | (vuoto) |
| source2 | source_dataset_id | r_dataset |
| source2 | source_row_ordinal | r_ordinal |
| source2 | x | r_x |
| source2 | branch | r_branch |

Nella tabella Exact key pairs inserire source_dataset_id ↔ source_dataset_id e source_row_ordinal ↔ source_row_ordinal. I due valori formano una chiave composta; non è sufficiente il solo ordinale, che può ripetersi tra Dataset sorgenti diversi. Impostare Join type = inner e Duplicate key policy = error. Nuovo ID chua.join.gui14.inner, se libero. Avviare Run → Run enabled analyses. Il collaudo ha prodotto 15 righe × 8 colonne, nell'ordine della famiglia Left; tutte le tuple coincidono con le righe attese e le colonne Right corrispondono al membro selezionato. In inner, i dtype originari sono conservati: r_ordinal è int64.

### 20.3 Left Join: mantenere le 145 righe

![Tavola 56 — Impostazioni Left Join e sorgenti](immagini/56_join_left.jpg)

*Tavola 56 (storica).* (1) Join type = left; (2) Duplicate key policy = error; (3) New Dataset ID; (4) Dataset Left; (5) Dataset Right.

Mantenere le sorgenti, colonne, alias e coppie di chiavi del precedente esempio. Impostare Join type = left, Duplicate key policy = error e nuovo ID chua.join.gui14.left. Il risultato verificato contiene 145 righe × 8 colonne. Le 15 righe con corrispondenza conservano i valori del membro; le altre 130 hanno r_dataset vuoto e r_ordinal, r_x e r_branch uguali a NaN. Le quattro colonne Left restano immutate. Una stringa Right vuota non distingue da sola una mancata corrispondenza da un valore testuale originariamente vuoto: per tale distinzione usare anche una colonna Right che abbia valori noti e presenti nelle righe corrispondenti.

Nel contratto CORE, Left Join promuove le colonne numeriche Right a float64 per rappresentare NaN; in questo esempio r_ordinal passa da int64 a float64. Le unità e i ruoli scientifici restano quelli originali. Il CORE rifiuta la promozione di valori interi Right oltre il limite di precisione esatta previsto dall'API; questo caso limite non è stato collaudato nello step. La mancanza di un valore non equivale a zero e non va interpretata come misura nulla.

### 20.4 Chiavi duplicate: espansione esplicita

![Tavola 57 — Join con chiave ripetuta e politica all](immagini/57_join_duplicates.jpg)

*Tavola 57 (storica).* (1) Source role; (2) Variable ID; (3) alias di output; (4) chiave member_id; (5) Join type = inner; (6) Duplicate key policy = all; (7) nuovo ID.

Per mostrare l'effetto della molteplicità, usare chua.split.full04.member3 sia come Left sia come Right. Selezionare primary: member_id, x; source2: member_id con alias r_member, y con alias r_y. Impostare la coppia member_id ↔ member_id, inner e all, con nuovo ID chua.join.gui14.duplicates. Il membro contiene 15 righe con lo stesso member_id: il CORE genera tutte le 225 coppie (15 × 15). Il confronto ha confermato tutte le quattro colonne, l'ordine delle coppie e i valori originari. Questo è un esempio di collaudo strutturale, non una tecnica per produrre nuove misure. Con la stessa configurazione e policy = error il CORE rifiuta la richiesta.

### 20.5 Provenienza, controlli e limiti

Come Merge Columns, Join by Key conserva le colonne di provenienza selezionate e registra ricetta, impronte delle sorgenti e mapping delle variabili nei metadati canonici. Non aggiunge automaticamente nuove colonne di lineage per ciascuna coppia. La corrispondenza deve essere scientificamente motivata dall'utente.

Sono stati verificati il rifiuto delle chiavi duplicate con error e il rifiuto di un inner join senza alcuna corrispondenza (Transform selects no output rows), senza registrare Dataset parziali. La regressione Merge Columns exact_key è riuscita byte per byte anche con opzioni Join inattive impostate su left/all. Il collaudo comprende i tipi di join inner e left e l'espansione esplicita inner/all; non è una validazione globale di tutte le combinazioni, HDF5, chiavi non finite, limiti di precisione intera o Dataset enormi. Non sono disponibili right/full outer join o associazione fuzzy attraverso questo contratto CORE. Le ottimizzazioni prestazionali rimangono un'attività separata.

 
## 21. Combine Selection


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 201 — Combine Selection, interfaccia attuale](immagini/201_current_combine_selection.jpg)

*Tavola 201.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.split.full04.member3; source2: chua.split.full04.member9. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.15.0. Combine Selection combina selezioni indipendenti da uno o più Dataset canonici. La selezione delle righe, la verifica della compatibilità degli schemi e la pubblicazione appartengono alla DATASET_TRANSFORM_API_v1. Il modulo configura il manifest; non implementa un motore di selezione alternativo. Le sorgenti restano inalterate.

Dataset Extract rimane disponibile per estrarre le regioni del grafico e riutilizzare le risorse Dataset Selection. Combine Selection offre inoltre un percorso diretto per descrivere regioni diverse per ogni sorgente senza produrre preventivamente un grafico. Le due interfacce si appoggiano alla stessa autorità CORE.

![Tavola 58 — Selezione Combine Selection](immagini/58_combine_operation.jpg)

*Tavola 58 (storica).* (1) Operation = combine_selection; (2) Run / recalculate now.

### 21.1 Configurazione delle regioni indipendenti

![Tavola 59 — Intervalli e rettangoli indipendenti](immagini/59_combine_regions.jpg)

*Tavola 59 (storica).* (1) Source of selections = regions; (2) Variables; (3) Source role; (4–5) X ID e Y ID; (6–7) X bounds e Y bounds; (8) Rows; (9) + Add; (10) Lineage prefix; (11) New Dataset ID; (12–13) Dataset sorgente.

In Analysis → Dataset Transform, scegliere Operation = combine_selection. Selezionare i Dataset mediante Dataset sources. Impostare Source of selections (Combine Selection) su regions. La tabella Independent regions (Combine Selection) definisce una regione per riga. È possibile usare più volte la stessa sorgente: ogni regione costituisce un membro indipendente, non un'operazione di unione insiemistica. Eventuali punti sovrapposti non vengono deduplicati automaticamente.

| Campo inglese | Significato |
|---|---|
| Source role | Ruolo della sorgente nella mappa, ad esempio primary o source2. |
| X ID | ID canonico della coordinata X. |
| Y ID | ID canonico distinto della coordinata Y. |
| X bounds | Estremi inclusivi min;max nelle unità originali di X. Vuoto = nessun limite X. |
| Y bounds | Estremi inclusivi min;max nelle unità originali di Y. Vuoto = nessun limite Y. |
| Rows | keep conserva la regione; exclude conserva il complemento dell'intera regione. |

Gli estremi devono essere finiti e ordinati. Due intervalli X/Y sulla stessa riga sono combinati con AND. Lasciarli entrambi vuoti con keep mantiene tutte le righe; exclude richiede almeno un intervallo esplicito. Non vengono effettuate conversioni implicite delle unità. Premere + Add per aggiungere regioni e Remove per rimuovere una riga di configurazione. I campi Saved Graph Selection e Saved Selection rows non si applicano in modalità regions.

Variables = all richiede la conservazione delle colonne tabellari e delle variabili ausiliarie nei bundle eterogenei; trace limita la selezione a X/Y. Il CORE determina l'operazione effettiva: concatenazione di tuple compatibili (concat_rows) oppure bundle long eterogeneo (curve_bundle). Nel primo caso Lineage prefix (Combine Selection), default selection_, determina gli ID delle sei colonne di provenienza. Nel secondo caso la provenienza è quella nativa del bundle, con ID, SHA-256, ordinale, binding X/Y e unità per membro. Con all, le colonne ausiliarie sono prefissate dall'identità del membro; i campi member_present_* indicano quale membro è presente. Zero e stringa vuota nelle colonne di altri membri sono segnaposto non interpretabili come misure. Il report transform_report.txt e i metadati transform.manifest e transform.effective documentano la ricetta.

Impostare un New Dataset ID non ancora presente. Selezionare Run / recalculate now, quindi Run → Run enabled analyses.

### 21.2 Esempio verificato: schemi compatibili

| Ruolo | Dataset | X ID | Y ID | X bounds | Y bounds | Rows |
|---|---|---|---|---|---|---|
| primary | chua.split.full04.member3 | x | y | -10;10 | (vuoto) | keep |
| source2 | chua.split.full04.member9 | x | y | -10;10 | -10;10 | exclude |

Impostare all, prefisso selection_ e nuovo ID chua.combine.gui15.compatible (se libero). Il risultato verificato contiene 15 righe e 18 colonne (12 originali e 6 di provenance). Tutti i valori delle tuple selezionate e la provenienza — compresi gli ordinali e le impronte delle due sorgenti — coincidono con quanto atteso. L'esclusione riguarda l'intero rettangolo della seconda sorgente, non due esclusioni indipendenti.

### 21.3 Esempio verificato: schemi differenti

![Tavola 60 — Regioni con ID X/Y differenti](immagini/60_combine_heterogeneous.jpg)

*Tavola 60 (storica).* (1) Variables = all; (2–3) binding X/Y della seconda sorgente; (4–5) estremi X/Y; (6) nuovo ID; (7) seconda sorgente.

| Ruolo | Dataset | X ID | Y ID | X bounds | Y bounds | Rows |
|---|---|---|---|---|---|---|
| primary | chua.project.gui06.family | x | y | -4;4 | (vuoto) | keep |
| source2 | chua.rename.gui08.final | voltage.V | current_mA | -2;2 | -10;10 | keep |

Con all, pubblicare un ID nuovo (nell'esempio chua.combine.gui15.heterogeneous). Il CORE ha generato un curve_family.table di 25 righe e 16 colonne, mantenendo le coordinate, la provenienza e le variabili ausiliarie associate ai singoli membri. I flag member_present_member1 e member_present_member2 distinguono le colonne effettivamente applicabili dai segnaposto di altri membri.

Ripetere con trace, ID nuovo chua.combine.gui15.trace. Sono state verificate le stesse 25 righe e le 10 colonne native della famiglia long, senza le colonne ausiliarie. Le X sono in V e le Y in mA per entrambe le sorgenti. Nessuna interpolazione o conversione implicita.

### 21.4 Creazione di una selezione dal grafico

![Tavola 61 — Due serie indipendenti nello stesso grafico](immagini/61_combine_graph_series.jpg)

*Tavola 61 (storica).* (1–2) serie c02 e c05; (3) Dataset della seconda serie; (4–5) variabili X/Y; (6) Add/update one series.

Per riprodurre il collaudo, rendere visibile Scientific Dataset Plot in Modules, abilitare Scientific dataset 2D in Analysis e aprire Series... . Creare le due serie c02 e c05, con sorgenti rispettivamente chua.split.full04.member3 e chua.split.full04.member9, X = x, Y = y, asse Left, label C02 left e C05 left. Ogni sorgente contiene 15 punti. Aggiungere ciascuna serie con Add/update one series. Avviare il Run della sola analisi Scientific Dataset Plot.

![Tavola 62 — Regione selezionata sul grafico reale](immagini/62_combine_graph_region.jpg)

*Tavola 62 (storica).* (1) Scientific dataset 2D; (2) Data / Variants; (3–4) estremi dell'intervallo X visualizzato.

In Plots selezionare Scientific dataset 2D e aprire Data / Variants → Select data... . Nella finestra Select graph data, selezionare entrambe le serie (Ctrl/Shift permette di scegliere più serie). Scegliere Graphical area, Keep selected e Draw area in graph. Tracciare l'intervallo desiderato direttamente sul grafico. Il grafico Scientific dataset 2D usa una selezione X; il grafico Scientific dataset 2D - rectangle selection è previsto per il rettangolo X/Y. Il test eseguito qui riguarda l'intervallo X.

La regione disegnata nella prova ha estremi di circa -11,05537 e -4,62182 V. GX-TXT ha selezionato gli ordinali da 4 a 10 inclusi in ciascun Dataset: sette righe per curva. Gli estremi dipendono dalla regione disegnata, quindi una ripetizione manuale può produrre limiti leggermente diversi; verificare i punti effettivamente inclusi.

![Tavola 63 — Salvataggio della selezione multimembro](immagini/63_combine_saved_dialog.jpg)

*Tavola 63 (storica).* (1) elenco delle due serie; (2) Graphical area; (3) Draw area in graph; (4) Keep selected; (5) Save Selection; (6) conferma della risorsa salvata sel_002.

Premere Save Selection, non Create Dataset. In questo modo si salva una risorsa Selection riutilizzabile, non una nuova tabella. Nell'esempio è stata registrata sel_002 di tipo members, con i due riferimenti alle serie e i relativi ordinali. Il messaggio GUI menziona Dataset Extract; la risorsa è utilizzabile anche in Dataset Transform. L'ID viene generato dalla Sessione e può differire in un'altra riproduzione.

### 21.5 Pubblicare la selezione o il suo complemento

![Tavola 64 — Riutilizzo della selezione grafica in Dataset Transform](immagini/64_combine_saved_config.jpg)

*Tavola 64 (storica).* (1) Source of selections = saved_members; (2) Saved Graph Selection; (3) Saved Selection rows; (4) Variables; (5) prefisso di lineage; (6) ID output; (7–8) sorgenti dell'esempio.

Tornare in Analysis → Dataset Transform, Operation = combine_selection. Impostare Source of selections = saved_members e scegliere la risorsa multimembro in Saved Graph Selection (members). La tabella Independent regions non viene utilizzata. Impostare Saved Selection rows = selected, Variables = all, prefisso selection_ e ID nuovo chua.combine.gui15.saved_selected. Per il collaudo sono state mantenute nella mappa le due sorgenti originali; i membri effettivi vengono risolti dalla risorsa salvata.

Ripetere scegliendo unselected e ID nuovo chua.combine.gui15.saved_unselected. In questa prova la risorsa era stata salvata con Keep selected. Selected ha pubblicato i 14 punti selezionati, unselected i 16 rimanenti. Entrambi gli output sono table.generic con 18 colonne. I 30 punti originali sono ripartiti esattamente tra i due risultati: nessuna perdita o duplicazione. Sono stati controllati valori, ordine, schema, unità, SHA-256, ID delle serie c02/c05 e ordinali originali per ogni tupla. Il trasporto CORE espande la risorsa nei membri della ricetta canonica transform.manifest; l'ID sel_002 è registrato nel report del modulo e nella configurazione runtime.

Le risorse scalari legacy x_range e rectangle restano utilizzabili tramite Dataset Extract; il selettore di questa operazione accetta members. Per riprodurre direttamente una regione scalare senza risorsa salvata usare regions.

### 21.6 Verifica con Dataset Extract

![Tavola 65 — La stessa selezione in Dataset Extract 1.3.0](immagini/65_combine_dataset_extract.jpg)

*Tavola 65 (storica).* (1) Run / recalculate now; (2) Rows; (3) Dataset selection; (4) Variables; (5) Output Dataset ID; (6) sorgente primaria.

Attivare Dataset Extract 1.3.0 da Configuration → Modules, mostrarlo in Analysis se necessario. Scegliere Rows = selected, Dataset selection = sel_002, Variables = all, sorgente primaria chua.split.full04.member3 e nuovo Output Dataset ID chua.extract.gui15.selected. Eseguire il solo Dataset Extract. Ripetere con Rows = unselected e ID chua.extract.gui15.unselected.

| Operazione | Dataset Transform | Dataset Extract |
|---|---:|---:|
| Selected | 14 × 18 | 14 × 18 |
| Unselected | 16 × 18 | 16 × 18 |

Il confronto ha verificato che ciascuna coppia di CSV è identica byte per byte. Dataset Extract non è stato modificato: mantiene la propria interfaccia più mirata all'estrazione grafica; Dataset Transform consente anche regioni indipendenti e le altre trasformazioni strutturali del manuale. Entrambi utilizzano la medesima API CORE.

### 21.7 Rifiuti e limiti

L'intervallo X 10;-10 è stato rifiutato con Region lower bound must not exceed upper bound; nessun CSV, metadato o voce di catalogo invalida è stata creata. Le impronte delle cinque sorgenti principali sono rimaste invariate. Regressione Join by Key: risultato identico byte per byte al precedente, con campi Combine inattivi.

Sono stati collaudati regioni numeriche keep/exclude, schemi compatibili ed eterogenei, proiezione trace e all, e selezioni multimembro salvate dal grafico X con selected/unselected in entrambi i moduli. Non è stato svolto un collaudo completo delle selezioni grafiche rettangolari, dei singoli punti, della modalità saved_members/trace, delle risorse legacy scalari, delle sorgenti modificate dopo il salvataggio, di HDF5 o dei dataset enormi. Nessun nuovo bug CORE rilevato nei casi eseguiti. La profilazione prestazionale del CORE resta un'attività separata.

 
## 22. Convert Units


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 202 — Convert Units, interfaccia attuale](immagini/202_current_convert_units.jpg)

*Tavola 202.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.project.gui06.family. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.16.0. Convert Units converte esplicitamente le unità delle variabili numeriche di un Dataset primario. Il CORE usa il proprio Unit Registry e la DATASET_TRANSFORM_API_v1 per calcolare i valori nelle unità richieste e pubblicare un nuovo Dataset. Il modulo non contiene formule numeriche di conversione. I valori canonici di tutte le variabili non selezionate, l'ordine delle righe, gli ID delle colonne e i Dataset di partenza rimangono invariati. L'output è table.generic; non viene dichiarata automaticamente la conservazione del contratto scientifico strutturato originale.

![Tavola 66 — Selezione Convert Units](immagini/66_units_operation.jpg)

*Tavola 66 (storica).* (1) Operation = convert_units; (2) Run / recalculate now.

### 22.1 Configurazione

![Tavola 67 — Conversione simultanea di tensione e corrente](immagini/67_units_scale.jpg)

*Tavola 67 (storica).* (1) Variable ID; (2) Target unit; (3) Assumed unit; (4) + Add; (5) Remove; (6) New Dataset ID; (7) sorgente primaria.

In Analysis → Dataset Transform scegliere Operation = convert_units e impostare Dataset sources → primary. Scorrere fino alla tabella Unit changes (Convert Units only). Le altre tabelle di configurazione restano visibili ma non vengono utilizzate per questa operazione.

| Campo inglese | Significato |
|---|---|
| Variable ID | ID canonico originale di una variabile tabellare numerica reale. |
| Target unit | Unità di destinazione, secondo i simboli e le definizioni accettati dal Unit Registry CORE; il campo è obbligatorio per ciascuna riga attiva. |
| Assumed unit | Unità sorgente assunta esplicitamente, soltanto se la variabile non ha un'unità dichiarata. Lasciare vuoto per variabili con unità già dichiarata. |

Aggiungere una riga per ciascuna variabile da convertire, senza ripetere gli ID. Le righe completamente vuote vengono ignorate. + Add aggiunge una configurazione; Remove la rimuove, senza cancellare colonne o dati. Occorre almeno una riga completa. Non confondere Target unit con un'etichetta grafica: la conversione modifica i valori numerici e l'unità canonica del risultato. Per conversioni non identiche il CORE usa float64. Una conversione identica conserva il tipo originale. Gli altri controlli, ad esempio tipo e ruolo della variabile, sono gestiti secondo il contratto CORE.

Impostare un New Dataset ID non ancora registrato, selezionare Run / recalculate now ed eseguire Run → Run enabled analyses. Non è possibile usare questo comando per sovrascrivere il Dataset sorgente.

### 22.2 Esempio verificato: V → mV e mA → A

Usare chua.project.gui06.family, ottenuto con Project Variables: 145 righe, colonne y, x, source_row_ordinal e source_dataset_id. X è espresso in V, Y in mA.

| Variable ID | Target unit | Assumed unit |
|---|---|---|
| x | mV | (vuoto) |
| y | A | (vuoto) |

Nuovo ID: chua.units.gui16.scale (se disponibile). Il CORE determina dal Unit Registry i fattori 1000 per X e 0,001 per Y. Il confronto indipendente ha verificato tutte le 145 coppie rispetto a x_mV = 1000 x_V e y_A = 0,001 y_mA, con errore assoluto massimo nullo nel confronto float64. Le quattro colonne e il loro ordine restano invariati; source_row_ordinal conserva il tipo int64 e source_dataset_id il tipo string. Gli ID delle variabili, le etichette di questo esempio e i ruoli semantici restano invariati. Le unità canoniche del nuovo Dataset sono mV e A.

Il report transform_report.txt contiene la ricetta di conversione. I metadati transform.manifest e transform.effective conservano i riferimenti alle sorgenti, le definizioni delle unità, i piani di conversione, le formule e i fattori effettivamente usati. Non vengono stimate automaticamente nuove incertezze.

### 22.3 Conversione inversa

![Tavola 68 — Ritorno alle unità originali](immagini/68_units_inverse.jpg)

*Tavola 68 (storica).* (1–2) unità di destinazione V e mA; (3) nuovo ID; (4) sorgente già convertita.

Impostare primary = chua.units.gui16.scale, le righe x → V e y → mA, Assumed unit vuoto, New Dataset ID = chua.units.gui16.inverse. Il risultato contiene nuovamente 145 righe e le quattro colonne nelle unità originali. Nel confronto con chua.project.gui06.family, gli errori assoluti massimi sono 1,7764 × 10⁻¹⁵ V e 8,8818 × 10⁻¹⁶ mA. Si tratta dell'ordinario arrotondamento delle operazioni float64, non di una perdita di righe o di un errore di scala. Una conversione seguita dalla sua inversa non garantisce identità bit per bit per i valori in virgola mobile. Gli ordinali e le identità delle sorgenti sono invece rimasti esattamente invariati.

### 22.4 Unità sorgente non dichiarata

![Tavola 69 — Assunzione esplicita di una quantità adimensionale](immagini/69_units_assumed.jpg)

*Tavola 69 (storica).* (1) variabile priva di unità dichiarata; (2) Target unit; (3) Assumed unit; (4) destinazione; (5) sorgente.

Un'unità vuota non significa necessariamente adimensionale. Per trattare una variabile numerica senza unità, specificare in Assumed unit l'unità fisica effettivamente nota. L'assunzione deve essere giustificata dall'origine dei dati; non serve a correggere silenziosamente un'unità incompatibile. Per assegnare un'unità senza riscalare i dati, usare la stessa unità in Assumed unit e Target unit.

Nella tabella Chua, source_row_ordinal è un ordinale intero, privo di unità dichiarata. Nell'esempio strutturale impostare Variable ID = source_row_ordinal, Target unit = 1, Assumed unit = 1, con primary = chua.project.gui06.family e output chua.units.gui16.assumed. Il simbolo 1 esprime esplicitamente una quantità adimensionale. L'output CSV è risultato identico byte per byte alla sorgente, e il tipo int64 è conservato. Cambia la dichiarazione di unità nel nuovo schema, non la sorgente. Il campo unit_assumptions della provenienza CORE registra variabile, unità assunta e source_schema_mutated=false.

Un'unità già dichiarata non può essere sostituita mediante Assumed unit; eventuali correzioni di metadata o calibrazioni devono seguire le procedure dedicate. Il CORE non consente all'assunzione di nascondere una calibrazione specifica della variabile. Le unità con definizioni affini o specifiche del provider dipendono dai piani CORE; lo step 16 ha collaudato soltanto conversioni moltiplicative e identità, non conversioni affini come °C → K.

### 22.5 Limiti scientifici e rifiuti verificati

Convert Units converte solo le variabili elencate. Non propaga automaticamente la conversione a colonne di incertezza, covarianza, coefficienti di fitting, etichette che includono unità scritte nel testo o altri riferimenti scientifici. Prima di analizzare un risultato, verificare la coerenza di tali informazioni. Le incertezze standard e le covarianze richiedono le appropriate regole di propagazione (ad esempio per trasformazioni affini la traslazione non si applica alla deviazione standard). Non applicare indiscriminatamente il medesimo piano a valori misurati e incertezze. Non è stata effettuata una verifica sistematica della conservazione delle relazioni di coordinata in questa operazione.

Il modulo adotta un controllo prudenziale sulle colonne x e y quando nel Dataset sono presenti anche le rispettive colonne x_unit/y_unit di famiglia: rifiuta una conversione non identica o un'assunzione, anche se tutti i membri hanno la stessa unità. Questo evita di pubblicare valori riscalati con dichiarazioni per membro incoerenti. La conversione coerente di famiglie eterogenee, con aggiornamento di tutti i relativi descrittori e metadati, non è implementata in questa versione. Per un singolo membro utilizzare una tabella con unità canoniche esplicite e verificate; non rimuovere informazioni sulle unità allo scopo di aggirare il controllo.

| Configurazione | Esito verificato |
|---|---|
| x da V ad A | Rifiuto CORE: Incompatible unit conversion 'V' → 'A'. |
| Variabile inesistente | Unknown source Variable ID. |
| Assumed unit compilata per x che è già in V | Cannot assume a unit for already declared x. |
| Ordinale senza unità dichiarata e senza assunzione | Richiesta di specificare Assumed unit. |
| Conversione diretta di x nella famiglia long con x_unit | Rifiuto prudenziale del modulo, Member-specific axis units. |

Nessuna delle cinque configurazioni non valide ha lasciato un CSV, un metadata o una voce di registro. Le impronte delle sorgenti e dei metadati controllati sono rimaste invariate. Ripetendo Combine Selection su sel_002, con la nuova tabella Unit changes ancora compilata ma inattiva, si è ottenuto un CSV identico byte per byte al precedente.

Il collaudo ha usato CSV reali, conversioni V/mV, mA/A, ritorno alle unità originali e assunzione adimensionale identica. Non costituisce un collaudo generale di unità affini, formule specifiche di variabile, valori non finiti, relazioni di coordinata, backend HDF5 o precisione estrema dei tipi interi. Nessun nuovo bug del CORE è stato riscontrato nelle prove eseguite. La profilazione del CORE su grandi Dataset rimane separata dallo sviluppo del modulo.

 
## 23. Calibrate Variables


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 203 — Calibrate Variables, interfaccia attuale](immagini/203_current_calibrate_variables.jpg)

*Tavola 203.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.units.gui16.inverse. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.17.0. Calibrate Variables applica ai valori canonici le calibrazioni numeriche già salvate nei metadati delle coordinate del Dataset primario. Il CORE Dataset Metadata conserva e verifica le impostazioni; la DATASET_TRANSFORM_API_v1 materializza i valori e pubblica il nuovo Dataset. L'adattatore non implementa formule numeriche e non modifica i coefficienti salvati. Il risultato è table.generic, conserva le righe complete nel loro ordine originario e non sovrascrive la sorgente.

La calibrazione efficace per una variabile q è:

$$q_{cal} = q_{out} + f (q-q_{in}),\quad f>0.$$

q_in e q_out sono le origini di ingresso e uscita nella stessa unità canonica di q; f è il fattore adimensionale positivo. Le tre impostazioni sono indipendenti dall'unità di visualizzazione, dal fattore di ingrandimento e dal pivot grafico. La sola configurazione dei coefficienti non modifica il payload canonico. La trasformazione applica la calibrazione soltanto alle variabili richieste.

![Tavola 70 — Selezione Calibrate Variables](immagini/70_calibrate_operation.jpg)

*Tavola 70 (storica).* (1) Operation = calibrate_variables; (2) Run / recalculate now.

### 23.1 Definire e salvare le calibrazioni nel Dataset

Nella pagina Dataset selezionare e attivare il Dataset. Aprire il menu delle azioni del Dataset (toolbar Datasets), quindi Coordinate units / magnification / calibration... . Si apre l'editor nativo delle coordinate. Selezionare la variabile nella tabella e premere Edit selected... . Le schede Display units, View magnification ed Effective calibration hanno scopi distinti.

![Tavola 71 — Coefficienti della calibrazione della tensione](immagini/71_calibrate_edit.jpg)

*Tavola 71 (storica).* (1) Effective calibration; (2) Calibration factor; (3) Input origin; (4) Output origin; (5) Apply.

Nel collaudo si è utilizzato chua.units.gui16.inverse (risultato dello step 16, 145 righe e quattro colonne). Per riprodurlo, verificare prima che le impostazioni di partenza siano quelle di identità; le revisioni dipendono dalla storia del Dataset. Nella scheda Effective calibration di x impostare Calibration factor = 2, Input origin = 1 V, Output origin = -1 V. In Display units scegliere mV; in View magnification scegliere fattore 1,5 e pivot 3 V. Premere Apply e chiudere l'editor della variabile. Per y impostare fattore 0,5, origine ingresso 0 mA e origine uscita 2 mA; lasciare inalterate le altre impostazioni e premere Apply. Questi coefficienti sono esempi dimostrativi, non una correzione sperimentale giustificata dei dati Chua.

![Tavola 72 — Impostazioni salvate e revisione osservata](immagini/72_calibrate_saved.jpg)

*Tavola 72 (storica).* (1) unità di visualizzazione di x; (2) calibrazione salvata di x; (3) calibrazione salvata di y; (4) revisione salvata; (5) Edit selected... .

Il riepilogo dell'editor mostra Saved settings, revision N. Nella prova si è partiti dalla revisione 0; dopo i due salvataggi la revisione era 2. Annotare la revisione effettiva mostrata nella propria Sessione: è una protezione contro la materializzazione di impostazioni modificate dopo il controllo dell'utente. L'editor dispone anche di Create Derived Dataset... per la materializzazione diretta; la nuova operazione del modulo offre un percorso integrato in Analysis mediante la stessa autorità CORE.

### 23.2 Materializzare soltanto le variabili selezionate

![Tavola 73 — Materializzazione di x e di un ordinale a calibrazione identica](immagini/73_calibrate_selected.jpg)

*Tavola 73 (storica).* (1) Variable IDs; (2) Expected saved coordinate revision; (3) New Dataset ID; (4) primary.

In Analysis → Dataset Transform scegliere Operation = calibrate_variables. Configurare la sorgente primaria e i seguenti campi. I campi appartenenti alle altre operazioni non partecipano alla ricetta.

| Campo inglese | Valore nell'esempio |
|---|---|
| Variable IDs (Calibrate Variables; semicolon-separated) | x;source_row_ordinal |
| Expected saved coordinate revision (Calibrate Variables) | 2 |
| New Dataset ID | chua.calibrate.gui17.x |
| Dataset sources → primary | chua.units.gui16.inverse |

Usare ID distinti e non vuoti delle variabili numeriche reali tabellari. Il modulo non richiede coefficienti propri: il CORE verifica la revisione indicata e legge i coefficienti salvati per i soli ID elencati. Il valore 0 indica l'assenza di un contesto persistente, secondo il contratto CORE. Scegliere una destinazione nuova e avviare Run → Run enabled analyses.

La calibrazione di x è x_cal = -1 + 2(x-1), in V. L'unità canonica resta V, benché Display unit sia mV. Non si applica il fattore di magnification 1,5 ai valori. L'ordinale source_row_ordinal è stato incluso per verificare la calibrazione identica: resta un int64 esatto. La variabile y non è stata selezionata e rimane numericamente identica.

Il collaudo ha confrontato tutte le 145 righe e le quattro colonne: errore assoluto massimo di x rispetto alla formula pari a 0 V nel confronto binary64; i valori y sono identici bit per bit dopo lettura numerica. In 69 celle di y la rappresentazione decimale del CSV cambia, pur rappresentando lo stesso numero binary64: la verifica scientifica non è una comparazione di stringhe decimali. I valori interi e testuali sono identici. Le sorgenti e i metadati delle calibrazioni salvate sono rimasti invariati dopo l'esecuzione.

### 23.3 Calibrazione consumata, calibrazione residua e seconda materializzazione

![Tavola 74 — Impostazioni del primo Dataset derivato](immagini/74_calibrate_derived.jpg)

*Tavola 74 (storica).* (1) calibrazione di y ancora non applicata; (2) calibrazione identica di x dopo la materializzazione; (3) unità display mV conservata; (4) revisione del nuovo Dataset.

Attivare il nuovo Dataset chua.calibrate.gui17.x e riaprire l'editor delle coordinate. Il CORE ha consumato la calibrazione di x, cioè ha sostituito i suoi coefficienti attivi con l'identità sul risultato (fattore 1, origini 0). Questo evita di applicare due volte la medesima calibrazione. La sorgente mantiene invece la propria calibrazione. L'impostazione di y, non consumata, è ereditata. La magnification e l'unità di visualizzazione compatibili sono conservate. Il pivot è trasformato con la calibrazione applicata; in questo esempio il pivot x = 3 V è un punto fisso della trasformazione e resta 3 V. Il nuovo Dataset ha revisione 1: non utilizzare automaticamente la revisione 2 del padre.

![Tavola 75 — Applicazione della calibrazione residua di y](immagini/75_calibrate_sequential.jpg)

*Tavola 75 (storica).* (1) x;y; (2) revisione 1 osservata nel derivato; (3) nuovo ID; (4) primo Dataset derivato come sorgente.

Ripetere Calibrate Variables sul primo derivato, selezionando x;y, revisione osservata 1, destinazione chua.calibrate.gui17.xy. Nel collaudo x non è cambiata (identità, bit per bit); è stata applicata a y soltanto la calibrazione residua y_cal = 2 + 0,5 y, in mA, con errore assoluto massimo 0 nel confronto binary64. Le 145 righe e le variabili ausiliarie restano intatte. La calibrazione di y è ora consumata e il pivot grafico di y è passato da 0 a 2 mA. Anche in questo caso il Dataset sorgente della seconda trasformazione conserva le proprie impostazioni.

### 23.4 Provenienza e limiti

Il report transform_report.txt contiene gli ID e la revisione attesa. I metadati canonici transform.manifest, transform.effective.calibrations e transform.source_coordinate_contexts conservano la ricetta, i coefficienti effettivamente consumati, la revisione, le impronte delle sorgenti e le decisioni di eredità. Il CORE gestisce il contesto delle coordinate nella stessa transazione di pubblicazione.

| Configurazione non valida | Esito verificato |
|---|---|
| Revisione 1 per la sorgente con revisione 2 | Rifiuto CORE: Coordinate context changed; reload before saving. |
| ID inesistente | Unknown calibration Variable ID. |
| x;x | Calibration Variable IDs must be distinct and nonempty. |
| Variabile testuale source_dataset_id | Calibration requires a real numeric variable. |

In tutti e quattro i casi non è stato pubblicato alcun risultato parziale. Per una revisione obsoleta riaprire l'editor, controllare le impostazioni e riportare la nuova revisione solo dopo averle verificate. Non correggere il numero alla cieca. La regressione Convert Units ha prodotto un CSV identico byte per byte al precedente, con i nuovi campi calibrazione inattivi.

Per il contratto CORE una calibrazione non identica usa float64 e rifiuta interi non rappresentabili esattamente in binary64 e overflow. Una calibrazione identica mantiene il tipo originale. Questi casi limite di errore non sono stati collaudati sistematicamente nello step. La calibrazione numerica non propaga automaticamente incertezze, covarianze o coefficienti di fitting. Per famiglie con unità o calibrazioni differenti fra membri, verificare separatamente il significato delle coordinate: non è stato collaudato questo caso. HDF5, nonfiniti, signed zero, grandi Dataset e concorrenza durante la pubblicazione non sono oggetto di questa verifica mirata. Nessun nuovo bug CORE rilevato nelle prove eseguite.

La scelta dell'adattatore è di richiedere esplicitamente ID e revisione letti nell'editor esistente, senza duplicare la UI di calibrazione. La revisione finale della GUI è prevista nel secondo blocco del piano.


## 24. Transform XY


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 204 — Transform XY, interfaccia attuale](immagini/204_current_transform_xy.jpg)

*Tavola 204.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.project.gui06.family. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.18.0. Transform XY applica una trasformazione affine a due variabili numeriche distinte del Dataset primario. Il CORE esegue l'intera ricetta attraverso DATASET_TRANSFORM_API_v1, compresa l'eventuale conversione esplicita delle unità di lavoro. Le colonne non selezionate e l'ordine delle righe vengono mantenuti. I due ID scelti restano gli ID delle coordinate nel risultato; il nuovo Dataset è table.generic e non sovrascrive la sorgente. Le coordinate trasformate sono float64, anche nel caso di una matrice identica.

$$
\begin{aligned}
X' &= aX+bY+t_x,\\
Y' &= cX+dY+t_y .
\end{aligned}
$$

Le due espressioni usano entrambe i valori X e Y di ingresso, dopo eventuali conversioni di unità: non si usa X' per calcolare Y'. La parte lineare è la matrice 2×2 con righe (a,b) e (c,d); la traslazione è (tx,ty). I coefficienti della matrice sono finiti e adimensionali. tx e ty sono espressi nelle rispettive unità di lavoro. Con b=c=0 i due assi possono rappresentare grandezze fisiche differenti. Se b oppure c è diverso da zero, occorre la stessa unità di lavoro dichiarata su entrambi gli assi: non si può interpretare una somma di volt e ampere come una rotazione fisicamente omogenea. Una matrice singolare non è necessariamente un errore, ma può perdere informazione; è responsabilità dell'utente scegliere una trasformazione adatta.

![Tavola 76 — Selezione Transform XY](immagini/76_xy_operation.jpg)

*Tavola 76 (storica).* (1) Operation = transform_xy; (2) Run / recalculate now.

### 24.1 Impostazione della ricetta

![Tavola 77 — Riscalamento, riflessione e traslazione indipendenti](immagini/77_xy_diagonal.jpg)

*Tavola 77 (storica).* (1–2) X/Y Variable ID; (3–4) working units opzionali; (5–8) coefficienti a,b,c,d; (9–10) traslazioni tx,ty; (11) Append row lineage; (12) prefisso; (13) nuovo ID; (14) sorgente primaria.

In Analysis → Dataset Transform scegliere Operation = transform_xy. Configurare il Dataset primario e scorrere ai campi Transform XY. Gli altri controlli, anche quando valorizzati da un'operazione precedente, restano inattivi.

| Campo inglese | Significato |
|---|---|
| X Variable ID / Y Variable ID | ID canonici distinti delle due variabili reali numeriche tabellari. |
| X / Y working unit (blank = source) | Unità in cui effettuare la trasformazione. Vuoto mantiene l'unità dichiarata della variabile. |
| a, b, c, d | Quattro coefficienti finiti della matrice, nei campi X from X, X from Y, Y from X, Y from Y. |
| tx / ty | Traslazioni finite nelle rispettive unità di lavoro. |
| Append row lineage | yes aggiunge sei colonne di provenienza; no mantiene soltanto le colonne già presenti. |
| Lineage prefix | Prefisso delle colonne di provenienza aggiunte, default xy_. |
| New Dataset ID | ID nuovo, non ancora registrato. |

I default della matrice sono a=d=1, b=c=tx=ty=0. Sono ammessi coefficienti negativi per riflessioni e valori decimali o in notazione scientifica. Le unità di lavoro non sono mere etichette: se indicate il CORE converte esplicitamente le coordinate prima di applicare la matrice, registrando la conversione nella ricetta. Se una variabile non ha un'unità dichiarata, non si assume automaticamente un'unità; usare Convert Units con un'assunzione scientificamente giustificata, se necessario.

Con lineage attivo le sei colonne identificano il membro, il Dataset sorgente immediato, il relativo SHA-256, l'ordinale zero-based originale e i binding X/Y. Il prefisso deve essere libero. La provenienza canonica della ricetta è registrata anche se si sceglie no. Eseguire Run → Run enabled analyses.

### 24.2 Riscalamenti indipendenti di tensione e corrente

Usare chua.project.gui06.family, una tabella di 145 righe e quattro colonne, con x in V e y in mA. Scegliere X=x, Y=y, lasciare vuote le due working units e impostare:

| a | b | c | d | tx (V) | ty (mA) |
|---:|---:|---:|---:|---:|---:|
| 2 | 0 | 0 | -0.5 | 1 | -2 |

Con Append row lineage = yes, prefisso xy_ e destinazione nuova chua.xy.gui18.diagonal, si ottengono x'=2x+1 V e y'=-0,5y-2 mA (le costanti additive hanno le unità dei rispettivi assi). L'output collaudato contiene 145 righe × 10 colonne. Il confronto integrale con le formule ha restituito errore assoluto massimo 0 in entrambe le coordinate nel calcolo binary64; gli ordinali, le stringhe identificative e le sei colonne di lineage sono esatti. Si tratta di una trasformazione dimostrativa, non di una calibrazione sperimentale del circuito.

### 24.3 Rotazione di 90° in un piano omogeneo

![Tavola 78 — Rotazione fra due coordinate espresse in mA](immagini/78_xy_mix.jpg)

*Tavola 78 (storica).* (1–2) binding delle due correnti; (3–6) matrice di rotazione; (7) sorgente.

Utilizzare chua.bundle.gui02.wide.tolerance, con 15 righe e cinque colonne. Le colonne y_member1 e y_member2 contengono le correnti delle due curve abbinate nel bundle wide. Scegliere X=y_member1 e Y=y_member2, unità di lavoro vuote (mA su entrambi gli assi). Il piano dell'esempio è quello delle due correnti, non il grafico tensione-corrente originale.

| a | b | c | d | tx | ty |
|---:|---:|---:|---:|---:|---:|
| 0 | -1 | 1 | 0 | 0 | 0 |

Questa è una rotazione antioraria di 90° nel piano cartesiano delle due correnti, con X'=-Y e Y'=X. Impostare lineage yes, prefisso xy_, nuovo ID chua.xy.gui18.mix. Il risultato verificato contiene 15 righe × 11 colonne, con le coordinate trasformate entrambe in mA. La tensione x e gli ordinali dei due membri non sono modificati. Tutti i risultati numerici coincidono con la rotazione attesa. Il bundle sorgente era già costruito con la tolleranza esplicita dello step 02; Transform XY non effettua un nuovo allineamento e non introduce interpolazione.

Per un angolo generico theta usare a=d=cos(theta), b=-sin(theta), c=sin(theta), calcolando e inserendo i coefficienti numerici. Le espressioni simboliche non sono accettate nei sei campi.

### 24.4 Trasformazione dopo conversione delle unità

![Tavola 79 — Unità di lavoro A e trasformazione affine](immagini/79_xy_convert.jpg)

*Tavola 79 (storica).* (1–2) unità di lavoro A; (3–4) traslazioni in A; (5) lineage disattivato; (6) nuovo ID.

Sulla stessa tabella wide scegliere gli stessi due binding, ma impostare X working unit = A e Y working unit = A. Il CORE converte ciascuna corrente da mA ad A prima di utilizzare i coefficienti.

| a | b | c | d | tx (A) | ty (A) |
|---:|---:|---:|---:|---:|---:|
| 1 | 0.5 | -0.25 | 1 | 0.001 | -0.002 |

Scegliere Append row lineage = no e nuovo ID chua.xy.gui18.convert. Il risultato collaudato contiene 15 righe × 5 colonne; la trasformazione produce X'=X+0,5Y+0,001 e Y'=-0,25X+Y-0,002, dove X e Y sono già in A. Le due unità di output sono A. Le altre colonne sono identiche; i piani di conversione registrano il fattore 0,001 per ciascuna delle due correnti. Il confronto numerico ha restituito errore massimo 0 nella precisione usata.

### 24.5 Contesti di calibrazione e provenienza

![Tavola 80 — Traslazione su un Dataset già derivato](immagini/80_xy_context.jpg)

*Tavola 80 (storica).* (1–2) traslazione x di 1 V e y nulla; (3) lineage disattivato; (4) Dataset derivato dello step 17.

Transform XY opera sui valori canonici, non su quelli mostrati nell'editor delle coordinate, e non materializza implicitamente le calibrazioni pendenti. Nel caso chua.calibrate.gui17.x la calibrazione di x era già stata applicata, mentre y conservava una calibrazione efficace non materializzata. Con X=x, Y=y, unità di lavoro vuote, matrice identica e tx=1, ty=0, lineage no, nuovo ID chua.xy.gui18.context, si ottiene la sola traslazione dei valori canonici di x. Il risultato contiene 145 righe × 4 colonne; y rimane numericamente invariata.

Il CORE tratta i due assi come coordinate trasformate e non riapplica le loro precedenti impostazioni di coordinate, neppure quando una riga della matrice è identica. Sul derivato i contesti attivi X/Y tornano all'identità; le impostazioni originali restano consultabili nella provenienza storica (transform.source_coordinate_contexts e transform.coordinate_inheritance). Il contesto della sorgente rimane invariato. Se è necessario applicare prima una calibrazione pendente, utilizzare Calibrate Variables come trasformazione esplicita.

### 24.6 Rifiuti verificati e limiti

| Configurazione | Esito |
|---|---|
| Rotazione tra x in V e y in mA | Rifiutata: Mixed-axis affine transformation requires equal working units. |
| Unità di lavoro A per una variabile in V | Rifiutata dal CORE: Incompatible unit conversion 'V' → 'A'. |
| Stesso ID per X e Y | Rifiutata: Transform XY requires distinct X and Y Variable IDs. |
| Coefficiente Inf | Rifiutata: Transform XY matrix requires six finite real coefficients. |

Non sono stati registrati output parziali. Nei quattro casi positivi sono stati verificati numeri, ordine, schema, unità, ruoli e provenienza, e le impronte delle sorgenti sono rimaste invariate.

La GUI richiede unità di lavoro dichiarate e identiche per mescolare gli assi, e impedisce cambi di unità e mescolamento sulle coordinate x/y accompagnate dalle rispettive colonne x_unit/y_unit di famiglia. È una salvaguardia prudenziale contro descrittori per membro incoerenti. La normalizzazione coerente di famiglie eterogenee non è oggetto di questa versione. Il modulo non propaga le incertezze e le covarianze, non ricalcola le grandezze ausiliarie o le etichette originali e non interpreta automaticamente la trasformazione come un cambio di sistema fisico. Verificare che gli altri campi restino scientificamente applicabili.

I collaudi hanno usato CSV con coordinate finite, incluse trasformazioni di dati già calibrati e conversioni moltiplicative. Non sono stati verificati sistematicamente valori mancanti/non finiti delle coordinate, overflow, interi estremi, conversioni affini di unità, matrici singolari, HDF5 o prestazioni su grandi Dataset. L'opzione CORE polar_output costituisce una funzionalità distinta da questa matrice affine e sarà valutata nell'inventario del secondo blocco. Nessun nuovo motore scientifico è stato introdotto.

 
## 25. Strumenti complementari e confini della versione

Inventario storico del 2 dicembre 2026 (step 19), riferito alla versione 0.18.0. Dataset Transform 0.19.0 aggiunge Baseline Correction, descritta nel capitolo 26. Il CORE dispone anche di baseline_correct, log_variables e smooth_curve, non ancora configurabili in questo modulo, e dell'opzione polar_output. Le funzionalità aggiuntive sono oggetto del secondo blocco del progetto e non sono ancora disponibili in Dataset Transform 0.18.0.

### 25.1 Raggruppamenti e calcolo di colonne

![Tavola 81 — Grouped Statistics nel catalogo Analysis & Services](immagini/81_inventory_grouped.jpg)

*Tavola 81 (storica).* (1) Grouped Statistics; (2) descrittore e disponibilità del modulo; (3) Enable module, qui non premuto.

Grouped Statistics 1.1.0 produce statistiche descrittive per una variabile di raggruppamento e una o più variabili numeriche. Non equivale a un raggruppamento strutturale arbitrario delle righe, né a un pivot generale. Dataset Group aggrega invece Dataset distinti nel catalogo.

![Tavola 82 — Dataset Expression nel catalogo](immagini/82_inventory_expression.jpg)

*Tavola 82 (storica).* (1) Dataset Expression; (2) descrittore e disponibilità; (3) Enable module, qui non premuto.

Dataset Expression 1.0.4 usa l'espressione controllata del CORE, i binding di variabili e scalari, Unit Registry e Numeric. Pubblica un risultato scalare o una serie con riferimento alle righe sorgenti. Non si presume che una colonna calcolata automaticamente risolva raggruppamenti, ID di riga, lag o allineamento temporale. Worksheet permette formule, snapshot, sort/filter e pubblicazione di rettangoli di celle entro i limiti del suo contratto, ma non costituisce un adattatore generale per tabelle enormi.

### 25.2 Curve e preparazione per il fitting

![Tavola 83 — Viewer complementari nel catalogo reale](immagini/83_inventory_viewers.jpg)

*Tavola 83 (storica).* (1) Configuration → Modules → Viewers; (2) Curve Fitter; (3) Worksheet; (4) Replicate Curves. Enabled è lo stato di visibilità, non una prova di avvio o di calcolo.

Il catalogo installato contiene Curve Fitter (viewer.dataset_curve_fit 0.46.2) e Curve Workbench (viewer.curve_workbench 2.21.20). Il codice e il manuale del primo confermano i comandi Baseline correction…, Logarithmic fitting… e Smooth into a separate Dataset… per una curva canonica. Il secondo espone la pubblicazione Cartesian/Polar/Both. Le ricette dei client usano il medesimo CORE Dataset Transform e le autorità Numeric o Native2D; queste funzionalità non saranno riscritte nel modulo. Il loro collaudo operativo in Dataset Transform appartiene ai successivi sottostep.

Il logaritmo scientifico pubblica ln(valore/riferimento), adimensionale, non una semplice scala logaritmica degli assi. Baseline e smoothing aggiungono colonne distinte, senza sovrascrivere i valori originali; occorre conservare le relative ricevute scientifiche e non attribuire automaticamente indipendenza agli errori dopo lo smoothing.

### 25.3 Ricampionamento, allineamento e altre trasformazioni

Numeric offre interpolazione e ricampionamento espliciti; Scientific Analysis Definition contiene operazioni di allineamento, anche con gruppi. La pubblicazione canonica generica e l'interfaccia dedicata devono essere verificate e sviluppate. Un overlay di curve non costituisce allineamento, e Resampling Inference è bootstrap/permutazione, non ricampionamento su griglia. Temporal Sets definisce intervalli/finestre persistenti, senza creare automaticamente nuovi Dataset.

Subset Rows, Join by Key, Curve Bundle e Split Family coprono casi specifici, non un pivot universale, una deduplicazione generale, l'imputazione dei mancanti o la trasposizione di tabelle eterogenee. La pianificazione delle nuove funzionalità è un documento di sviluppo separato; nessun controllo non ancora presente è richiesto per riprodurre le 18 operazioni di questa versione.

### 25.4 Anteprima e validazione

L'API CORE permette plan e viste in sola lettura senza pubblicazione. Dataset Transform 0.18.0 usa ancora il normale Run per creare il risultato; l'anteprima non distruttiva e la GUI contestuale appartengono allo step 21. Una vista non è un Dataset registrato. Non è stato introdotto un risultato provvisorio mediante pubblicazione e cancellazione.

Le tre nuove tavole sono schermate del catalogo reale, senza Sessione aperta; non sono esempi di esecuzione delle funzionalità da sviluppare. I moduli non sono stati attivati o modificati in questa verifica.


## 26. Baseline Correction


**Configurazione nell’interfaccia 0.38.0 — constant.**

![Tavola 205 — Baseline Correction — constant, interfaccia attuale](immagini/205_current_baseline_correct.jpg)

*Tavola 205.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.bundle.gui02.wide.exact. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


**Configurazione nell’interfaccia 0.38.0 — asls.**

![Tavola 206 — Baseline Correction — asls, interfaccia attuale](immagini/206_current_baseline_asls.jpg)

*Tavola 206.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.bundle.gui02.wide.exact. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.19.0. L'operazione stima un fondo B e pubblica il segnale corretto Ycorr = Y - B, mantenendo tutte le colonne originali e gli ordinali di provenienza. Il CORE DATASET_TRANSFORM_API_v1 delega la stima a NUMERIC_API_v1, la stessa autorità usata da Curve Fitter. La nuova tabella non è una modifica del Dataset sorgente. Nessun fitting dei picchi, interpolazione, correzione di unità o propagazione automatica delle incertezze è implicito nella ricetta.

![Tavola 84 — Selezione Baseline Correction](immagini/84_baseline_operation.jpg)

*Tavola 84 (storica).* (1) Operation = baseline_correct; (2) Run / recalculate now.

### 26.1 Preparazione e controlli

Selezionare Analysis → Dataset Transform, Operation = baseline_correct e la sorgente primaria. X e Y devono essere ID distinti di variabili tabellari float32/float64. Le coordinate sono quelle canoniche; non si applica una calibrazione pendente. Selezionare esplicitamente la regione da analizzare mediante Subset Rows o Combine Selection prima di usare questa operazione: la versione 0.19.0 elabora la tabella primaria completa, non un rettangolo grafico né i campi di selezione di un'altra operazione. La pubblicazione è table.generic e conserva i valori originali, l'ordine e le colonne abilitate. I risultati numerici aggiunti sono float64 con l'unità Y.

![Tavola 85 — Sottrazione di una costante esplicita](immagini/85_baseline_constant.jpg)

*Tavola 85 (storica).* (1–2) X/Y Variable ID; (3) Baseline method; (4) Constant mode; (5) Constant value; (6) Nonfinite pairs; (7–9) ID delle tre nuove variabili; (10) New Dataset ID; (11) sorgente primaria.

| Campo inglese | Significato |
|---|---|
| Baseline method | constant, linear, polynomial, asls |
| Constant mode | explicit (valore indicato), mean (media dei valori Y validi), median (mediana) |
| Constant value | Valore finito nelle unità Y, letto soltanto con constant/explicit |
| Polynomial degree | Grado intero non negativo per polynomial |
| Lambda / Asymmetry p / Maximum iterations / Relative weight tolerance / Grid policy | Impostazioni AsLS, lette soltanto con asls |
| Nonfinite pairs | error (default) rifiuta coppie X/Y non finite; omit esclude queste coppie dalla stima e lascia NaN nelle nuove colonne alle loro posizioni |
| Baseline output Variable ID | ID nuovo, default baseline |
| Corrected output Variable ID | ID nuovo, default corrected_y |
| Source row ordinal Variable ID | ID nuovo, default baseline_source_row_ordinal; uint64, base zero |
| New Dataset ID | ID libero del risultato |

I tre ID aggiunti devono essere distinti e non collidere con le colonne originali. I campi inattivi sono ignorati dalla ricetta. Non si può sovrascrivere una tabella esistente. Il limite dichiarato dal CORE è 2.000.000 righe selezionate; questo non costituisce un benchmark su grandi Dataset.

### 26.2 Constant e Linear

Usare chua.bundle.gui02.wide.exact (200 righe × 5 colonne, griglia x uniforme, tensione in V; y_member1 e y_member2 in mA). La prova usa i valori Chua come fixture numerica; la baseline scelta non è una correzione sperimentale giustificata della caratteristica del circuito.

Impostare X=x, Y=y_member1, method=constant, Constant mode=explicit, Constant value=0.5 mA, Nonfinite pairs=error, ID delle variabili predefiniti e nuovo ID chua.baseline.gui20_01.constant. Eseguire Run → Run enabled analyses. Il risultato contiene 200 righe × 8 colonne, B=0,5 mA e Ycorr=Y-0,5 mA. Tutti i valori attesi sono stati verificati; errore massimo della baseline 0 nel confronto binary64.

Con mean o median la costante è stimata dai valori Y delle coppie finite ammesse. Mean è verificata nel caso omit del paragrafo 26.5; median è disponibile secondo il contratto CORE, ma non è stata collaudata in un Run positivo separato.

Ripetere dalla stessa sorgente con method=linear, New Dataset ID=chua.baseline.gui20_01.linear, lasciando gli altri ID predefiniti. Linear stima B(X)=aX+b per minimi quadrati (non è una retta imposta da due punti). I campi Constant mode/value e Polynomial degree sono inattivi. Il risultato 200×8 è stato confrontato con una regressione indipendente: scarto massimo della baseline 6,44×10⁻¹⁵ mA.

### 26.3 Polynomial

![Tavola 86 — Baseline polinomiale di secondo grado e ID personalizzati](immagini/86_baseline_polynomial.jpg)

*Tavola 86 (storica).* (1) Method = polynomial; (2) degree = 2; (3–5) nuovi ID delle variabili; (6) destinazione.

Scegliere la stessa sorgente wide exact, X=x, Y=y_member1, polynomial, degree=2, error. Impostare fitted_baseline, corrected_current, original_ordinal come ID delle tre nuove colonne e chua.baseline.gui20_01.polynomial come destinazione. Il CORE stima il polinomio di grado 2 mediante minimi quadrati. Il risultato ha 200 righe × 8 colonne, con unità e tipi originali conservati; scarto massimo 9,33×10⁻¹⁵ mA rispetto al riferimento indipendente. Un grado troppo elevato può assorbire caratteristiche reali del segnale: la bontà numerica del fit non dimostra l'esistenza di un fondo fisico.

### 26.4 Asymmetric Least Squares

AsLS usa una penalizzazione sulle differenze seconde del fondo e pesi asimmetrici aggiornati in modo iterativo:

$$
min_Bleft[sum_i w_i(Y_i-B_i)^2+lambdasum_i(B_{i+2}-2B_{i+1}+B_i)^2
ight].
$$

Il CORE Numeric usa il risolutore QR sparso aumentato, senza formare le equazioni normali. I pesi sono p per residuo positivo e 1-p altrimenti; sono pesi algoritmici, non pesi di precisione delle misure. Lambda controlla la regolarità in ordine di campionamento; non possiede un significato fisico indipendente dalla densità dei campioni.

![Tavola 87 — AsLS con griglia uniforme](immagini/87_baseline_asls.jpg)

*Tavola 87 (storica).* (1) Method; (2) lambda; (3) p; (4) massimo iterazioni; (5) tolleranza; (6) grid policy; (7) nonfinite policy; (8) ID destinazione.

Per il caso verificato, scegliere la stessa sorgente e gli stessi binding; method=asls, lambda=1000, p=0.01, Maximum iterations=50, Relative weight tolerance=0.000001, Grid policy=uniform_x, Nonfinite pairs=error, ID di output predefiniti, New Dataset ID=chua.baseline.gui20_01.asls. Le 200 righe rimangono inalterate nelle colonne originali. Il CORE ha riportato converged=1, iterations=8 e relative_weight_change=0. La verifica indipendente della soluzione pesata sul piccolo caso ha trovato uno scarto massimo di 3,70×10⁻¹¹ mA. Il risultato contiene 200 righe × 8 colonne. Non si usa un secondo algoritmo nel modulo: il calcolo di riferimento è solo una verifica sui risultati già pubblicati dalla GUI.

L'intervallo ammesso per lambda è 0 < lambda ≤ 10¹⁶; per p è 10⁻⁸ ≤ p ≤ 1−10⁻⁸, per le iterazioni 1–500 e per la tolleranza 0 ≤ tolerance < 1. X deve essere strettamente monotona e univoca, anche decrescente. uniform_x richiede griglia quasi uniforme secondo la tolleranza del CORE, verificata dopo eventuali omissioni. sample_index dichiara invece che la penalizzazione opera sulle righe consecutive anche in una griglia non uniforme; non effettua ricampionamento, e non rappresenta una penalizzazione uniforme nella coordinata fisica. Il caso positivo sample_index non è stato collaudato separatamente. La mancata convergenza rifiuta la pubblicazione, non restituisce un fondo presunto valido.

### 26.5 Coppie mancanti e conservazione delle righe

![Tavola 88 — Baseline con omissione esplicita delle coppie non finite](immagini/88_baseline_omit.jpg)

*Tavola 88 (storica).* (1) Y=r_x; (2) mean; (3) omit; (4) nuovo ID; (5) sorgente Left Join.

Usare chua.join.gui14.left, 145 righe × 8 colonne; scegliere X=x, Y=r_x, method=constant, Constant mode=mean, Nonfinite pairs=omit, ID predefiniti e destinazione chua.baseline.gui20_01.omit. La tabella contiene 15 corrispondenze valide e 130 NaN nella variabile destra r_x. La baseline è la media delle 15 coppie valide, espressa in V, non la media di 145 valori con zeri fittizi. Il risultato ha 145 righe × 11 colonne; baseline e corrected_y sono NaN esattamente nelle 130 posizioni escluse. Gli ordinali originali da 0 a 144 e tutte le colonne sorgente sono preservati. La verifica indipendente della media ha rilevato scarto massimo 8,88×10⁻¹⁶ V. Con Nonfinite pairs=error la stessa richiesta viene rifiutata. Omit riguarda la stima, non la rimozione delle righe dal risultato.

### 26.6 Provenienza, rifiuti e limiti

Il report transform_report.txt contiene ricetta, autorità e ID. I metadati transform.effective.baseline_receipt contengono provider, sorgente e SHA, coordinate originali, metodo, impostazioni, conteggi, diagnostica AsLS e dichiarazione di incertezza non propagata. transform.baseline_lineage collega la correzione alla variabile corrected_y (o al suo ID personalizzato). Non attribuire indipendenza agli errori del segnale corretto soltanto perché si dispone di una curva più regolare. La baseline è stimata dai dati e la sua incertezza non è inclusa automaticamente.

| Prova negativa | Esito verificato |
|---|---|
| NaN/Inf con error | Rifiuto; richiede omit esplicito |
| AsLS uniform_x su wide tolerance irregolare | Rifiuto per griglia non uniforme |
| AsLS, massimo 1 iterazione e tolleranza 0 | Rifiuto per mancata convergenza |
| Baseline output Variable ID = x già presente | Rifiuto per collisione |

Nessun output parziale registrato. Cinque casi positivi e quattro rifiuti sono stati verificati attraverso la GUI, con confronti indipendenti di dati, ordine, schema, unità, ordinali e provenienza. La regressione Transform XY ha prodotto un CSV identico byte per byte a quello precedente.

La versione 0.19.0 non espone baseline ad ancore, non fa fitting dei picchi, non applica filtri di altre operazioni, non aggiorna automaticamente l'incertezza e non contiene algoritmi di correzione propri. I test sono su CSV piccoli: restano da verificare separatamente median positivo, sample_index positivo, HDF5, estremi numerici e grandi Dataset. Il limite numerico documentato non prova prestazioni adeguate. La revisione contestuale della GUI resta prevista nel secondo blocco.


## 27. Logarithmic Variables


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 207 — Logarithmic Variables, interfaccia attuale](immagini/207_current_log_variables.jpg)

*Tavola 207.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.split.full04.member4. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.20.0. L'operazione aggiunge da 1 a 16 colonne di logaritmi naturali di rapporti adimensionali. Il CORE Dataset Transform delega i calcoli a NUMERIC_API_v1 (log_ratio); non vengono eseguiti logaritmi nel codice dell'adattatore.

$$
z=\ln\left(\frac{q}{q_{ref}}\right),\qquad q>0,\quad q_{ref}>0.
$$

Il riferimento ha la stessa unità canonica di q. Il risultato z ha unità 1. Non è il logaritmo di una grandezza dimensionale isolata e non equivale a rappresentare un grafico su assi logaritmici. La base è e, non 10. Il valore z può essere negativo quando q è minore del riferimento, anche se q è strettamente positivo.

![Tavola 89 — Selezione Logarithmic Variables](immagini/89_log_operation.jpg)

*Tavola 89 (storica).* (1) Operation = log_variables; (2) Run / recalculate now.

### 27.1 Configurazione e dominio

In Analysis → Dataset Transform scegliere log_variables e un Dataset primario. Nella tabella Logarithmic variables (1 to 16 bindings), aggiungere una riga per ciascuna trasformazione richiesta. Tutte le colonne originali abilitate e tutte le righe della sorgente sono mantenute. La tabella pubblicata è table.generic.

![Tavola 90 — Una variabile logaritmica con riferimento 5 V](immagini/90_log_single.jpg)

*Tavola 90 (storica).* (1) Source Variable ID; (2) New Variable ID; (3) Positive reference; (4) Add; (5) Source row ordinal Variable ID; (6) New Dataset ID; (7) sorgente primaria.

| Campo inglese | Significato |
|---|---|
| Source Variable ID | ID canonico di una variabile tabellare float32 o float64 |
| New Variable ID | ID nuovo e distinto per il risultato logaritmico |
| Positive reference (source unit) | Riferimento numerico finito, strettamente positivo, nella stessa unità della variabile sorgente |
| Source row ordinal Variable ID (Logarithms) | ID nuovo dell'ordinale sorgente uint64, base zero; default log_source_row_ordinal |
| New Dataset ID | ID libero del risultato |

Add aggiunge un binding; Remove elimina la configurazione di una riga della tabella, non i dati del Dataset. Le righe completamente vuote vengono ignorate; quelle incomplete vengono rifiutate. Occorrono da 1 a 16 binding completi. Il riferimento deve essere esplicito, non viene dedotto dal nome della grandezza. L'adattatore controlla lo schema e rifiuta coordinate x/y con colonne di unità per membro e unità canonica assente. Una coordinata omogenea o di un membro estratto con unità canonica dichiarata può essere trasformata. Il CORE cancella l'unità comune di un asse long quando le unità dei membri differiscono; il controllo prudenziale non pretende di certificare la coerenza di colonne arbitrarie costruite esternamente.

La trasformazione opera sui valori canonici, non su quelli visualizzati dopo magnification o calibrazione pendente. Se sono necessarie una calibrazione, una conversione di unità o una selezione delle righe, eseguire prima le relative operazioni esplicite. Le variabili logaritmiche richiedono floating point reale: non si trasformano implicitamente gli ordinali interi.

L'intero Dataset primario viene elaborato, senza filtri impliciti. Se un valore di una delle variabili richieste è zero, negativo, NaN o infinito, il CORE rifiuta l'intera pubblicazione. Non sostituisce i valori, non usa il valore assoluto e non scarta righe. Valori mancanti nelle colonne originali non trasformate possono invece essere conservati. Il calcolo CORE usa blocchi fino a 65.536 righe; il risultato conserva il tipo delle colonne originali, aggiunge logaritmi float64 con unità 1 e un ordinale uint64. La profilazione del CORE su grandi Dataset rimane separata.

### 27.2 Un logaritmo: tensione del ramo destro

Usare chua.split.full04.member4 (14 righe × 12 colonne), membro estratto della famiglia Chua. La tensione x è positiva, espressa in V, e varia approssimativamente da 3,15 V a 13,54 V. Configurare una riga x / ln_voltage / 5; Source row ordinal Variable ID = log_source_row_ordinal; New Dataset ID = chua.log.gui20_02.single (se libero). Eseguire Run → Run enabled analyses.

La nuova colonna rappresenta ln(x / (5 V)). Il riferimento 5 V è dimostrativo, non deriva da un modello fisico del circuito. Il risultato verificato contiene 14 righe × 14 colonne. I valori originali, inclusi gli ordinali, sono conservati. L'errore assoluto massimo sul logaritmo rispetto alla verifica indipendente è 3,33×10⁻¹⁶. Applicando la relazione matematica x = 5 exp(z) ai valori pubblicati, l'errore assoluto massimo di ricostruzione è 3,55×10⁻¹⁵ V. Quest'ultimo confronto è una verifica numerica esterna del risultato; non è una nuova funzione di pubblicazione inversa del modulo.

### 27.3 Più logaritmi con riferimenti differenti

![Tavola 91 — Due binding logaritmici e ordinale personalizzato](immagini/91_log_multiple.jpg)

*Tavola 91 (storica).* (1–3) primo binding; (4–6) secondo binding; (7) ID dell'ordinale; (8) destinazione; (9) sorgente primaria.

Usare replicate.Chua_Fig2b_right_calibration.profile (200 righe × 40 colonne), profilo delle repliche del ramo destro. Le variabili parameter (V) e y_std (mA) sono entrambe positive nel Dataset della prova.

| Source Variable ID | New Variable ID | Positive reference |
|---|---|---:|
| parameter | ln_voltage | 5 |
| y_std | ln_spread | 0.02 |

Impostare original_ordinal come ID dell'ordinale e chua.log.gui20_02.multiple come nuovo Dataset. La prima trasformazione usa 5 V; la seconda 0,02 mA. Il risultato verificato contiene 200 righe × 43 colonne; gli errori massimi dei due logaritmi sono 3,33×10⁻¹⁶ e 1,11×10⁻¹⁶. Le ricostruzioni indipendenti danno errori massimi di 3,55×10⁻¹⁵ V e 3,47×10⁻¹⁸ mA. I valori non finiti delle colonne non richieste restano non finiti, senza influire sul dominio delle variabili trasformate. Il logaritmo di y_std è utilizzato qui per dimostrare la trasformazione di una seconda quantità positiva con unità differente; non è una propagazione d'incertezza né una stima della deviazione standard in spazio logaritmico.

### 27.4 Provenienza scientifica e rinomina

La ricevuta transform.effective.logarithm_receipt registra provider, binding, unità, riferimento, SHA256 della sorgente, dominio, base e conteggio. transform.logarithm_lineage associa il riferimento immutabile all'ID attivo della colonna. Il CORE decide inverse_eligible e, quando necessario, inverse_reason. Questi metadati non implicano un modello di errore o una particolare interpretazione statistica della risposta trasformata.

![Tavola 92 — Rinomina di una colonna logaritmica](immagini/92_log_rename.jpg)

*Tavola 92 (storica).* (1) Source ID; (2) New ID; (3) Display label; (4) ordine non modificato.

Come verifica complementare, scegliere Rename/Reorder con sorgente chua.log.gui20_02.single. Impostare Source ID = ln_voltage, New ID = log_voltage_alias, Display label = Log voltage ratio, ordine vuoto e ID del nuovo Dataset = chua.log.gui20_02.renamed. Eseguire il normale Run. Il risultato mantiene 14 righe e 14 colonne e tutti i valori originari: 42 rappresentazioni decimali float64 sono state riserializzate, ma i rispettivi valori binari sono identici bit per bit. Testi e interi sono identici. La ricevuta storica conserva ln_voltage, mentre il binding attivo è log_voltage_alias, con inverse_eligible=1 e riferimento 5 V. Non si deve riscrivere il riferimento storico in funzione di una nuova etichetta.

La relazione q = q_ref exp(z) è l'inversa matematica. La ritrasformazione di predizioni ottenute da un fitting logaritmico richiede invece l'interpretazione e le politiche scientifiche del CORE (log_response_retransform, log_response_plan e log_response_interpretation). La mediana e la media fisica non coincidono in generale; non attribuire automaticamente una distribuzione lognormale ai dati. Il modulo non pubblica in questo capitolo un fitting o una funzione di ritrasformazione fisica delle predizioni.

### 27.5 Rifiuti verificati e limiti

| Prova negativa | Esito |
|---|---|
| x negativo nel membro 3 | Rifiuto CORE per dominio |
| x_std contenente zero | Rifiuto CORE per dominio |
| y_sem non finito | Rifiuto CORE per dominio |
| Riferimento 0 | Rifiuto prima della pubblicazione |
| ID risultato già presente tra le variabili sorgenti | Rifiuto |
| source_row_ordinal intero | Rifiuto per dtype |

Nessuna delle sei richieste ha creato un Dataset parziale. Le due prove positive, la rinomina e il controllo della regressione Baseline Correction sono stati eseguiti dalla GUI. Sono stati verificati schema, unità, ricevute, valori e provenienza. Il codice CORE utilizzato non è stato modificato.

La prima prova sul membro estratto evidenziava una regola troppo restrittiva dell'adattatore, che rifiutava x solo per la presenza della colonna x_unit. È stato corretto il controllo sulla disponibilità dell'unità canonica comune e ripetuta la prova originale. Non è stato alterato il Dataset per ottenere l'accettazione. La didascalia del riferimento può risultare troncata nel repeater su schermi stretti: il significato completo è indicato sopra; l'interfaccia contestuale è prevista nello step 21.

Non sono stati svolti collaudi dedicati con unità eterogenee, riferimento estremo, float32, limite di 16 binding, più blocchi da 65.536 righe o HDF5. La trasformazione inversa è stata controllata numericamente e come idoneità documentata nel lineage; non costituisce un nuovo comando GUI di ritrasformazione. Il collaudo non è un benchmark.

 
## 28. Selettori Namespace e Dataset

La micropatch CORE 013 aggiorna il riquadro **Dataset sources (Analysis Source Map API v1)** senza cambiare la versione 0.20.0 del modulo. Si applica anche agli altri moduli che adottano la stessa API. Le tavole precedenti mostrano la disposizione dei selettori prima di questa micropatch; i ruoli delle sorgenti e le ricette rimangono validi.

![Tavola 93 — Selettori indipendenti per due sorgenti a finestra larga](immagini/93_namespace_wide.jpg)

*Tavola 93 (storica).* (1) Add source; (2) Source ID primario; (3–4) Namespace e Dataset della prima sorgente; (5–6) Namespace e Dataset della seconda sorgente; (7) Remove.

Per ogni sorgente selezionare prima **Namespace**, poi **Dataset ID**. La lista include i Dataset canonici del namespace esatto (non dei suoi discendenti) e dei contratti ammessi dalla sorgente. Il namespace pending non è selezionabile. Aggiungere una sorgente con + Add source. I namespace delle sorgenti possono essere diversi; non cambia il namespace Current della Sessione.

Modificando il namespace di una riga, l'eventuale Dataset non appartenente al nuovo namespace viene deselezionato: scegliere esplicitamente il nuovo Dataset. Gli altri ruoli e le altre sorgenti restano invariati. Rimuovere una sorgente non cancella il suo Dataset. I ruoli obbligatori sono protetti. La configurazione salvata mantiene l'ID canonico di ogni Dataset; alla riapertura viene mostrato il suo namespace effettivo. Un ID non disponibile viene mantenuto per revisione, non sostituito automaticamente. Un filtro di namespace senza Dataset è uno stato transitorio della GUI. Durante il caricamento del Catalog, le scelte potrebbero non essere ancora disponibili.

![Tavola 94 — Disposizione a tre righe per sorgente alla larghezza minima](immagini/94_namespace_compact.jpg)

*Tavola 94 (storica).* (1) Source ID; (2–3) Namespace e Dataset primari; (4–5) Namespace e Dataset della seconda sorgente. Sotto 1000 px di larghezza del pannello i due selettori occupano ciascuno una riga intera. La disposizione torna compatta ampliando la finestra. I tooltip mostrano il testo completo se eccezionalmente lungo.

Esempio collaudato con Merge Columns, modalità exact_key: primary nel namespace module/analysis.dataset_transform, Dataset chua.bundle.gui02.wide.exact; source2 nel namespace module/curve.replicate_analysis/studies/Chua_Fig2b_left_calibration, Dataset replicate.Chua_Fig2b_left_calibration.profile. Chiave x ↔ parameter; colonne primary x e y_member1, source2 parameter e y_mean con alias original_x e original_mean. Il risultato chua.merge.namespace.mp013 è di 200 righe × 4 colonne, pubblicato mediante CORE nel namespace module/analysis.dataset_transform, indipendentemente dai namespace delle sorgenti. Le tuple sono state confrontate e le sorgenti non sono state modificate.

Questa modifica riguarda l'interfaccia condivisa, non le autorizzazioni di pubblicazione. L'accesso in lettura a namespace diversi non conferisce diritti di scrittura.


## 29. Smooth Curve


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 208 — Smooth Curve, interfaccia attuale](immagini/208_current_smooth_curve.jpg)

*Tavola 208.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.bundle.gui02.wide.exact. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.21.0. Smooth Curve prepara un nuovo Dataset con il segnale smussato e la componente rimossa. La DATASET_TRANSFORM_API_v1 delega tutti i calcoli alla funzione pubblica smooth di NUMERIC_API_v1, la stessa autorità scientifica utilizzata dai client specialistici. Il modulo non contiene filtri o regressori propri.

Per ogni coppia valida la nuova risposta è il valore stimato dal metodo scelto e il residuo è

$$
r_i = Y_i - \widehat{Y}_i .
$$

Le righe, l'ordine e le colonne originali rimangono nel Dataset derivato table.generic. Due nuove colonne float64, con l'unità canonica di Y, contengono risposta filtrata e residuo; un ordinale uint64 indica la riga originale (base zero). L'output non è un nuovo insieme di misure indipendenti. La scelta del filtro e della finestra dipende dal significato fisico del segnale.

![Tavola 95 — Selezione Smooth Curve](immagini/95_smooth_operation.jpg)

*Tavola 95 (storica).* (1) Operation = smooth_curve; (2) Run / recalculate now.

### 29.1 Sorgente e configurazione

Scegliere Analysis → Dataset Transform, Operation = smooth_curve. Nel riquadro Dataset sources, con la micropatch 013, selezionare prima il namespace, poi il Dataset primario. Usare una sola sorgente. X e Y sono ID canonici distinti di variabili tabellari float32/float64. X deve essere strettamente crescente, senza duplicati; non viene effettuato ordinamento automatico. Se necessario, preparare una curva singola o un intervallo mediante un'operazione esplicita di estrazione, selezione o ordinamento. Non concatenare curve diverse per ottenere artificialmente una sequenza monotona. La ricetta 0.21.0 usa l'intera tabella primaria, senza filtri impliciti dalle altre operazioni.

![Tavola 96 — Media mobile e campi comuni](immagini/96_smooth_mean.jpg)

*Tavola 96 (storica).* (1–2) ID X e Y; (3) metodo; (4) finestra; (5) grado; (6) iterazioni robuste; (7) trattamento nonfiniti; (8–10) ID delle nuove colonne; (11) destinazione; (12–13) namespace e Dataset sorgente.

| Campo inglese | Significato |
|---|---|
| X / Y Variable ID (Smooth Curve) | ID canonici delle coordinate originali |
| Smoothing method | moving_mean, moving_median, savitzky_golay, local_polynomial, lowess, loess |
| Window (positive odd sample count) | Conteggio intero positivo dispari di campioni (non una durata o una larghezza fisica) |
| Polynomial degree (blank = method default) | Per i metodi polinomiali: default CORE 2, tranne LOWESS 1; ignorato per media/mediana mobile |
| Robust iterations (LOWESS / LOESS only) | Ripesature robuste, 0–10; default 2, ignorato dagli altri metodi |
| Nonfinite pairs (Smooth Curve) | error (default) oppure omit esplicito |
| Smoothed output Variable ID | Nuovo ID; default smoothed_y |
| Residual output Variable ID | Nuovo ID; default smoothing_residual |
| Source row ordinal Variable ID (Smoothing) | Nuovo ID; default smoothing_source_row_ordinal |
| New Dataset ID | ID libero del risultato |

I tre ID di variabile devono essere distinti e nuovi. Il CORE usa i valori canonici, non la magnification o le calibrazioni pendenti. Non si convertono implicitamente le unità. Premere Run → Run enabled analyses. Gli altri campi visibili non partecipano alla ricetta.

### 29.2 Moving Mean e Moving Median

Con finestra W dispari, media mobile e mediana mobile operano sui campioni centrati rispetto alla posizione corrente; agli estremi il CORE riduce la finestra ai campioni disponibili (endpoint_policy=shrink). Non vengono aggiunti campioni artificiali. Sulla griglia irregolare la distanza fisica associata a una finestra di W campioni può variare.

Usare il namespace module/analysis.dataset_transform e la sorgente chua.bundle.gui02.wide.exact, 200 righe × 5 colonne, X=x (V), Y=y_member1 (mA). Impostare moving_mean, window=5, error, gli ID delle tre nuove colonne predefiniti e nuovo ID chua.smooth.gui20_03.mean. Ripetere con moving_median, stesso W, nuovo ID chua.smooth.gui20_03.median. Grado e iterazioni robuste non sono utilizzati. Entrambi i risultati hanno 200 righe × 8 colonne, con tutte le risposte attese verificate; scarto massimo 0 mA nel confronto binary64. La finestra è dimostrativa: i dati Chua sono fixture di collaudo, non un trattamento sperimentale giustificato.

### 29.3 Savitzky–Golay

![Tavola 97 — Savitzky–Golay su griglia uniforme](immagini/97_smooth_sg.jpg)

*Tavola 97 (storica).* (1) metodo; (2) window=7; (3) degree=2; (4) destinazione; (5) sorgente.

Savitzky–Golay usa un polinomio locale su una griglia X uniforme. Il CORE Numeric invoca sgolayfilt del pacchetto Octave signal; la finestra deve essere dispari e non maggiore del numero di coppie valide, il grado intero non negativo e minore della finestra. Per riprodurre la prova usare la sorgente wide exact del paragrafo precedente, savitzky_golay, W=7 e grado 2. Gli altri campi restano ai valori comuni (error, ID predefiniti); destinazione chua.smooth.gui20_03.sg. Il risultato 200×8 è stato confrontato indipendentemente con un filtro Savitzky–Golay con valutazione polinomiale agli estremi: scarto massimo 5,33×10⁻¹⁵ mA.

Non applicare questo metodo a una griglia irregolare come se i campioni fossero equispaziati. Il CORE rifiuta il caso. Il ricampionamento, se necessario, è una trasformazione distinta.

### 29.4 Local Polynomial

![Tavola 98 — Polinomio locale su griglia irregolare](immagini/98_smooth_local.jpg)

*Tavola 98 (storica).* (1) metodo; (2–3) finestra e grado; (4–6) ID personalizzati; (7) sorgente non uniforme.

Il metodo local_polynomial stima, per ciascuna posizione, un polinomio locale mediante i valori effettivi di X; usa una finestra piena traslata agli estremi (shift_full_window). Il grado è intero non negativo e inferiore al numero di campioni nella finestra. Non è un fit globale né una interpolazione su una nuova griglia.

Usare chua.bundle.gui02.wide.tolerance (15×5, griglia X irregolare), X=x, Y=y_member1. Impostare local_polynomial, W=5, grado=2, error; ID locali local_y, local_residual e original_ordinal; destinazione chua.smooth.gui20_03.local. Il risultato 15×8 conserva le coordinate e le altre colonne originali. Confronto indipendente con minimi quadrati locali: scarto massimo 2,66×10⁻¹⁵ mA.

### 29.5 LOWESS e LOESS

![Tavola 99 — LOWESS con ripesatura robusta](immagini/99_smooth_lowess.jpg)

*Tavola 99 (storica).* (1) lowess; (2) finestra 7; (3) grado vuoto, default 1; (4) una iterazione robusta; (5) destinazione.

LOWESS e LOESS usano il medesimo motore Numeric di regressione polinomiale locale pesata: il primo seleziona per default il grado 1 e il secondo il grado 2. Il grado può essere esplicitamente 1 o 2 in entrambi. La finestra è il numero di vicini X più prossimi, con pesi tricube; a parità di distanza la priorità è alla X minore. L'eventuale ripesatura robusta usa il peso bisquare su sei volte la mediana dei residui assoluti. Non si deve interpretare questo peso algoritmico come incertezza della misura.

La finestra dispari deve essere compresa fra degree+3 e min(N,1001), dove N è il numero di coppie valide. Le ripesature sono da 0 a 10. Il CORE limita la dimensione a un milione di righe e il lavoro LOWESS a 50 milioni di unità conservative N·window·(degree+1)²·(iterations+1). Non vengono applicati riduzioni o ripieghi di grado in modo silenzioso.

Sulla tabella wide tolerance del paragrafo 29.4 scegliere lowess, W=7, degree vuoto, robust iterations=1, error e ID predefiniti, destinazione chua.smooth.gui20_03.lowess. Il CORE ha usato il grado 1 e completato una ripesatura. Ripetere con loess, W=7, degree vuoto, robust iterations=0, destinazione chua.smooth.gui20_03.loess: il CORE registra il metodo canonico lowess con grado 2. Entrambi i risultati contengono 15 righe × 8 colonne. Il confronto indipendente con regressione pesata mediante SVD, scelta esplicita dei vicini e ripesatura bisquare per il caso LOWESS ha restituito scarti massimi 1,78×10⁻¹⁵ e 3,11×10⁻¹⁵ mA. Non sono state eseguite tutte le combinazioni di grado, finestra e numero di ripesature.

### 29.6 Valori mancanti e gap

![Tavola 100 — Omissione esplicita delle coppie non finite](immagini/100_smooth_omit.jpg)

*Tavola 100 (storica).* (1) Y=r_x; (2) moving_mean; (3) omit; (4) destinazione; (5) sorgente Left Join.

Usare chua.join.gui14.left, 145×8, X=x e Y=r_x in V, moving_mean, W=5, omit, ID predefiniti e destinazione chua.smooth.gui20_03.omit. Sono presenti 15 coppie finite e 130 non finite. Il CORE calcola lo smoothing sulle coppie finite e riallinea i risultati alle posizioni originali; entrambe le colonne generate restano NaN nelle 130 posizioni escluse. Output 145×11, scarto massimo 0 V sulle coppie valide. Le righe originali non vengono eliminate. Con error la stessa richiesta è rifiutata.

Attenzione: omit restringe le finestre alla sequenza dei campioni validi, quindi un gap interno può essere attraversato dalla finestra di smoothing. Non è una modalità di segmentazione automatica né di imputazione. Se i segmenti ai due lati del gap non devono comunicare, preparare e filtrare esplicitamente segmenti indipendenti. La griglia uniforme richiesta da Savitzky–Golay è verificata dopo l'omissione.

### 29.7 Provenienza e limiti inferenziali

Le ricevute transform.effective.smoothing_receipt e i binding transform.smoothing_lineage registrano provider, sorgente e SHA256, ID X e Y originali, metodo richiesto/effettivo, finestra, grado, policy agli estremi, conteggi, diagnostica robusta e la dichiarazione smoothing_induces_correlated_errors_no_parameter_inference. Entrambe le nuove risposte (filtrata e residuo) portano questa dipendenza. Il residuo Y−Ysmoothed non è di per sé rumore indipendente, né l'incertezza del nuovo valore è automaticamente quella originale. Il filtro può modificare picchi, ampiezze e transitori. Non si propaga automaticamente covarianza o incertezza.

![Tavola 101 — Rinomina delle colonne con conservazione del lineage](immagini/101_smooth_rename.jpg)

*Tavola 101 (storica).* (1) Source ID; (2) New ID; (3) Display label; (4) ordine originario mantenuto.

La verifica con Rename/Reorder usa chua.smooth.gui20_03.sg, rinomina smoothed_y in filtered_current e smoothing_residual in removed_current, etichette Filtered current e Removed current, ordine vuoto, nuovo Dataset chua.smooth.gui20_03.renamed. Le 200 tuple sono identiche a livello dei valori tipizzati; il CORE conserva entrambe le ricevute storiche e ricollega i binding agli ID nuovi. La rinomina non elimina la dipendenza statistica.

### 29.8 Esiti e rifiuti verificati

| Prova negativa | Esito |
|---|---|
| Finestra 4 | Rifiuto: finestra positiva dispari |
| Savitzky–Golay su wide tolerance | Rifiuto: griglia non uniforme |
| X non ordinata (famiglia intera) | Rifiuto: X non strettamente crescente |
| X con duplicati (join con 225 righe) | Rifiuto: coordinate duplicate |
| NaN/Inf con error | Rifiuto: specificare omit se scientificamente appropriato |
| ID smoothed uguale a x | Rifiuto: gli ID generati devono essere nuovi |

Tutti e sei i rifiuti sono stati verificati senza alcuna pubblicazione parziale. Le sette prove positive hanno verificato dati, schema, unità, ordine, residui, ordinali, namespace e ricevute. La regressione Logarithmic Variables ha restituito un CSV identico byte per byte dopo aver selezionato la sorgente del profilo nel relativo namespace di studio tramite micropatch 013. Il CORE non è stato modificato.

Il limite di un milione di righe non è una misura di prestazione. Non sono stati verificati sistematicamente HDF5, float32, finestre estreme, ogni combinazione robusta, overflow, casi limite di rango locale e gap interni separati. La revisione globale dell'interfaccia e l'anteprima appartengono allo step 21; la profilazione CORE rimane un'attività separata.


## 30. Polar Coordinates


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 209 — Polar Coordinates, interfaccia attuale](immagini/209_current_polar_coordinates.jpg)

*Tavola 209.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.bundle.gui02.wide.exact. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.22.0. L'operazione GUI polar_coordinates usa la ricetta pubblica DATASET_TRANSFORM_API_v1 project_variables con l'opzione polar_output. Non è un nuovo algoritmo né un nuovo ID di operazione CORE. Il motore geometrico Native2D esegue il calcolo a blocchi; Unit Registry e Dataset Transform gestiscono le unità, la materializzazione, lo schema e la pubblicazione. Tutti i 21 ID di operazione Dataset Transform già presenti nel CORE sono esposti nella GUI, cui si aggiunge questa configurazione dell'opzione polare.

Siano X e Y le due coordinate espresse nella stessa unità di lavoro, O=(ox,oy) l'origine e alpha la direzione dello zero, misurata in senso antiorario da +X. Per i punti diversi dall'origine:

$$
r=\sqrt{(X-o_x)^2+(Y-o_y)^2},\qquad
\theta=\operatorname{mod}_{2\pi}\left[s\left(\operatorname{atan2}(Y-o_y,X-o_x)-\alpha\right)\right],
$$

dove s=+1 per counterclockwise e s=−1 per clockwise. L'angolo è normalizzato in [0,2π), o [0,360°) se richiesto in gradi. Il campo Theta-zero direction usa sempre gradi da +X, anche quando il risultato è in radianti. L'origine è espressa nell'unità comune dopo eventuale conversione. Al raggio nullo il CORE pubblica theta=0 come segnaposto e una variabile booleana theta_defined=false: quell'angolo è indefinito. Il raggio è sempre non negativo, non è un valore cartesiano con segno.

![Tavola 102 — Selezione Polar Coordinates](immagini/102_polar_operation.jpg)

*Tavola 102 (storica).* (1) Operation = polar_coordinates; (2) Run / recalculate now.

### 30.1 Configurazione

Selezionare una sola sorgente primaria attraverso Namespace e Dataset ID (micropatch 013). Usare due ID distinti di variabili tabellari float32/float64 con unità canoniche dichiarate. Con Common working unit vuoto, le due unità devono coincidere; altrimenti specificare un'unità comune compatibile. Le conversioni sono esplicite ed eseguite dal CORE prima della geometria. Non è lecito considerare volt e ampere coordinate dello stesso piano fisico senza un modello esplicito di normalizzazione. Il modulo non presume fattori di scala o unità per variabili prive di dichiarazione. Non sostituisce le unità per membro di una famiglia senza una normalizzazione coerente.

![Tavola 103 — Coordinate cartesiane e polari, origine traslata](immagini/103_polar_both.jpg)

*Tavola 103 (storica).* (1–2) ID delle coordinate; (3) unità comune; (4) rappresentazione; (5–6) origine; (7) zero angolare; (8) verso; (9) unità dell'angolo; (10–12) nuovi ID; (13–14) lineage e prefisso; (15) ID destinazione; (16–17) namespace e Dataset sorgente.

| Campo inglese | Significato |
|---|---|
| X / Y Variable ID (Polar Coordinates) | ID canonici distinti delle due coordinate reali |
| Common working unit (blank = same source unit) | Unità comune, dichiarata esplicitamente se si desidera una conversione |
| Polar representation | both mantiene le colonne cartesiane (nelle unità di lavoro se convertite); polar elimina soltanto le due coordinate selezionate dalla destinazione |
| Polar origin X / Y (working unit) | Coordinate finite dell'origine nelle unità di lavoro |
| Theta-zero direction (degrees from +X) | Direzione fisica dello zero, in gradi antiorari da +X |
| Positive angle direction | counterclockwise o clockwise |
| Output angle unit | rad oppure deg |
| Angle / Radius / Angle-defined output Variable ID | Nuovi ID distinti, default theta, r, theta_defined |
| Append row lineage / Lineage prefix | yes aggiunge sei colonne di provenienza per riga, default polar_; no non le aggiunge |
| New Dataset ID | ID nuovo, non ancora registrato |

La ricetta conserva l'ordine originale e tutte le altre colonne abilitate. Non applica calibrazioni pendenti o trasformazioni di visualizzazione. L'output è table.generic; theta e r sono float64, la variabile angle-defined è bool. Il raggio ha l'unità comune, l'angolo rad o deg. La provenienza canonica è sempre conservata, anche senza le sei colonne aggiuntive. Con both e una conversione esplicita, le due colonne cartesiane del risultato sono convertite, ma le sorgenti restano immutate. Non viene ricalcolata automaticamente l'incertezza di altre variabili o la covarianza polare.

### 30.2 Tutti i quadranti e l'origine

Usare chua.smooth.gui20_03.sg (200 righe × 8 colonne, prodotto dallo step 20.03), nel namespace module/analysis.dataset_transform. Scegliere X=smoothed_y e Y=smoothing_residual, unità comune vuota (mA su entrambi), representation=both, origin X=-2.2392471308243094 e origin Y=0, theta-zero=0, direction=counterclockwise, angle unit=rad. Impostare theta/r/theta_defined, lineage yes/polar_, output chua.polar.gui20_04.both (se libero). Premere Run → Run enabled analyses.

La scelta dell'origine coincide esattamente con la coppia canonica all'ordinale 3, non con un valore approssimato letto graficamente. Il Dataset di prova contiene coordinate relative nei quattro quadranti. Alcuni residui sono molto piccoli e servono qui come fixture numerica; la trasformazione non è una rappresentazione fisica delle variabili elettriche del circuito. Nel risultato 200×17, le otto colonne originali sono mantenute, sei colonne polar_ registrano la provenienza e tre colonne descrivono le coordinate polari. All'ordinale 3: theta=0, r=0, theta_defined=0. In tutti gli altri casi theta_defined=1. Errore massimo sul raggio 0 mA, sull'angolo circa 3,95×10⁻¹⁶ rad nel confronto indipendente circolare.

### 30.3 Pubblicazione soltanto polare e cambio di unità

![Tavola 104 — Polar-only, correnti in A e angoli orari in gradi](immagini/104_polar_only.jpg)

*Tavola 104 (storica).* (1) unità A; (2) polar; (3) zero 30°; (4) clockwise; (5) deg; (6–8) ID generati; (9) lineage disattivato; (10) destinazione; (11) sorgente.

Scegliere chua.bundle.gui02.wide.exact (200×5), X=y_member1, Y=y_member2, Common working unit=A, representation=polar, origine 0/0 A, theta-zero=30, clockwise, deg, ID angle_deg/radius_A/valid_angle, lineage no, destinazione chua.polar.gui20_04.polar. Il CORE converte esplicitamente entrambe le correnti da mA ad A con fattore 0,001, poi converte le coordinate. Le due colonne cartesiane selezionate non compaiono nel risultato; le altre tre colonne (tensione e ordinali delle due curve) sono conservate. Risultato 200×6, errore massimo raggio 2,17×10⁻¹⁹ A, angolo 1,14×10⁻¹³ gradi. Nessun punto all'origine in questa prova.

### 30.4 Direzione dello zero diversa e verso orario

![Tavola 105 — Origine traslata, zero a 90°, angoli orari](immagini/105_polar_shifted.jpg)

*Tavola 105 (storica).* (1–2) origine traslata; (3) zero a 90°; (4) clockwise; (5) deg; (6) lineage no; (7) destinazione.

Ripetere l'esempio 30.2 mantenendo origine e coordinate, ma impostare theta-zero=90, clockwise, deg, lineage no, destinazione chua.polar.gui20_04.shifted. Risultato 200×11. L'origine rimane indefinita (theta_defined=0) indipendentemente dal verso e dallo zero; tutti i raggi sono uguali al primo esempio, errore massimo angolare 1,42×10⁻¹⁴ gradi. Gli angoli devono essere confrontati tenendo conto della periodicità, non mediante una differenza lineare vicino a 0 e a un giro completo: l'arrotondamento può rappresentare lo stesso angolo con zero invece del valore numericamente arrotondato a 2π.

### 30.5 Provenienza e controlli

Il CORE registra transform.manifest, transform.effective.effective_options.polar_scientific_policy e i piani di conversione, compreso il frame effettivo, la normalizzazione positive_full_turn e la policy zero_placeholder_with_explicit_angle_defined0. Il nome dell'operazione CORE è project_variables, mentre il report del modulo identifica polar_coordinates. La provenienza delle colonne smoothed_y/smoothing_residual viene propagata dal CORE a theta e r nei casi both e shifted: lo smoothing non diviene indipendente cambiando il sistema di coordinate. Il report della prova confronta le ricevute storiche di entrambe le dipendenze.

| Prova negativa | Esito |
|---|---|
| X in V e Y in mA, unità comune vuota | Rifiuto: unità comuni richieste |
| Conversione esplicita mA → V | Rifiuto CORE per incompatibilità dimensionale |
| Stesso ID per X e Y | Rifiuto |
| ID theta già esistente | Rifiuto per collisione |
| Coordinate mancanti in Left Join | Rifiuto per coordinate finite e complete |

Nessuna delle cinque richieste lascia pubblicazioni parziali. La micropatch 014 (bug 250) corregge un errore diagnostico del worker: le celle canoniche mancanti (None) vengono ora rifiutate prima della conversione a float, con il messaggio Polar publication requires finite complete XY rows; select valid rows explicitly. La ricetta con mancanti è stata ripetuta dalla GUI dopo la patch e non ha creato alcun Dataset. Il caso valido 30.2 è stato ripetuto e ha prodotto CSV byte-identico. Se è necessario eliminare punti non finiti, scegliere esplicitamente le righe valide mediante Subset Rows prima di questa operazione; non si applica un'omissione automatica.

Tre risultati positivi, cinque rifiuti, schema, unità, frame, lineage, namespace privato, regressione post-patch e Smooth Curve sono stati controllati. Il calcolo di riferimento Python è utilizzato soltanto per la verifica in sola lettura dei risultati GUI, non per produrre Dataset. Non si sono collaudati sistematicamente HDF5, float32, più blocchi, valori estremi, conversioni affini delle unità, both con conversione esplicita, né polar-only con ancestry di smoothing. I metodi di conversione restano quelli nativi; la profilazione CORE è separata. Il modulo non espone un comando autonomo per l'inversa polare-cartesiana, né modifica i Viewer.


## 31. Resample Grid


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 210 — Resample Grid, interfaccia attuale](immagini/210_current_resample_grid.jpg)

*Tavola 210.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.bundle.gui02.wide.tolerance. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.23.0. Resample Grid crea un nuovo Dataset X/Y a partire da una serie numerica canonica. Il modulo configura le operazioni pubbliche dataset_resample_uniform e dataset_resample di NUMERIC_API_v1 (provider math.numeric); la generazione della griglia e l'interpolazione appartengono al provider esistente. DATASET_PUBLICATION_API_v2 pubblica il risultato e il report in una transazione raggruppata, verificando la revisione della sorgente alla preparazione e al commit. Resample Grid non è un nuovo ID di DATASET_TRANSFORM_API_v1. Il modulo usa l'API di lettura Table Stream attraverso il provider Numeric e non accede direttamente al formato di memorizzazione.

Il risultato contiene soltanto le due nuove variabili float64: coordinata e risposta derivata. La risposta dichiara la nuova coordinata nel suo schema. Le unità canoniche X e Y sono mantenute. Non si trasferiscono per posizione colonne ausiliarie o ordinali di osservazioni originali, perché le righe della nuova griglia non rappresentano necessariamente misure originali. La sorgente non viene modificata.

![Tavola 106 — Selezione Resample Grid](immagini/106_resample_operation.jpg)

*Tavola 106 (storica).* (1) Operation = resample_grid; (2) Run / recalculate now.

### 31.1 Configurazione

Usare una sola sorgente primaria attraverso i selettori Namespace/Dataset ID. X e Y devono essere ID canonici distinti di variabili tabellari float32/float64, ordinarie grandezze numeriche con unità dichiarate (1 per adimensionale). La X della serie valida deve essere strettamente crescente e priva di duplicati. Non si ordina o si deduplica automaticamente una curva. Non si applicano conversioni, calibrazioni pendenti o trasformazioni di visualizzazione. L'allineamento con riferimenti temporali è un'operazione distinta.

![Tavola 107 — Griglia uniforme e interpolazione lineare](immagini/107_resample_uniform.jpg)

*Tavola 107 (storica).* (1–2) ID X/Y; (3) modalità uniform; (4–6) start, stop, step; (7) metodo; (8) estrapolazione; (9) coppie non finite; (10–11) ID delle nuove variabili; (12) destinazione; (13–14) namespace e sorgente.

| Campo inglese | Significato |
|---|---|
| X / Y Variable ID (Resample Grid) | ID canonici delle coordinate originali |
| Target grid type | uniform oppure explicit |
| Uniform grid start / stop / step | Estremi finiti e passo positivo, nell'unità X, obbligatori solo in uniform |
| Explicit X coordinates | Lista finita di coordinate separate da punto e virgola, strettamente crescente; solo in explicit |
| Interpolation method | nearest, linear, cubic, spline, pchip |
| Extrapolation policy | error, nan, nearest, linear, method |
| Nonfinite source pairs | error oppure omit |
| New grid Variable ID | ID della nuova coordinata, default grid_x |
| Interpolated Variable ID | ID della risposta derivata, default resampled_y |
| New Dataset ID | Nuovo ID libero nella Sessione |

I due ID di output devono essere distinti. I campi delle altre operazioni sono inattivi. Le colonne non selezionate non vengono pubblicate né interpolate implicitamente. Questa versione lavora su una serie X/Y alla volta; è possibile ricampionare separatamente altre risposte con la stessa griglia esplicita, ma non viene dichiarato automaticamente un allineamento multi-variabile.

Il provider usa il contratto di Octave interp1: nearest sceglie il campione più vicino, linear interpola per segmenti, spline è cubica spline, pchip è cubica a tratti Hermite a preservazione di forma. Nell'implementazione Octave di questa installazione cubic è alias di pchip, non un diverso algoritmo matematico. Nearest e linear richiedono almeno due coppie valide, i metodi cubici almeno tre secondo il contratto Numeric. Il metodo deve essere scelto scientificamente; un ricampionamento per interpolazione non comprende un filtro anti-aliasing.

### 31.2 Griglia uniforme

Usare chua.bundle.gui02.wide.tolerance nel namespace module/analysis.dataset_transform (15 righe, X=x in V, Y=y_member1 in mA). Impostare uniform, start=-13 V, stop=-3 V, step=0.3 V, linear, extrapolation=error, nonfinite=error, ID grid_x e resampled_y, nuovo Dataset ID chua.resample.gui20_05.uniform. Eseguire Run → Run enabled analyses.

La griglia è definita da X_i = start + i·step, con i a partire da zero e ultimo punto non oltre stop secondo la tolleranza numerica del CORE. Non si forza l'aggiunta dell'estremo finale con un intervallo più corto. In questo esempio 34 punti, da -13 V a -3,1 V: -3 V non cade sulla griglia. Il report registra stop_requested e stop_actual. Il risultato contiene 34 righe × 2 colonne, in formato HDF5 scelto da CORE Storage Auto; scarto massimo della risposta lineare 0 mA nel confronto indipendente.

### 31.3 Griglia esplicita

![Tavola 108 — PCHIP su coordinate scelte esplicitamente](immagini/108_resample_explicit.jpg)

*Tavola 108 (storica).* (1) explicit; (2) lista X; (3) pchip; (4–5) ID personalizzati; (6) destinazione.

Sulla stessa sorgente, scegliere explicit e scrivere -13;-11.3;-8.7;-5.1;-3. Lasciare inattivi start/stop/step. Impostare pchip, error/error, ID voltage_grid e interpolated_current e nuovo Dataset chua.resample.gui20_05.explicit. Il risultato contiene 5 righe × 2 colonne: le cinque coordinate richieste e le rispettive risposte. Scarto massimo rispetto al riferimento PCHIP indipendente 2,22×10⁻¹⁶ mA. La griglia esplicita può essere irregolare; non viene effettuato un ordinamento o un ricampionamento supplementare.

### 31.4 Estrapolazione

![Tavola 109 — Nearest con NaN espliciti all'esterno del dominio](immagini/109_resample_extrapolation.jpg)

*Tavola 109 (storica).* (1) coordinate comprese anche fuori dal dominio; (2) nearest; (3) nan; (4) destinazione.

| Policy | Comportamento fuori dall'intervallo X delle coppie valide |
|---|---|
| error | Rifiuta l'intera richiesta (default) |
| nan | Mantiene il punto della nuova griglia e assegna NaN alla risposta |
| nearest | Mantiene costante la risposta dell'estremo più vicino |
| linear | Prolunga la retta dei due campioni dell'estremo pertinente |
| method | Usa l'estrapolazione del metodo numerico selezionato |

Nella prova nearest_nan, stessa sorgente wide.tolerance, griglia esplicita -14;-13;-10;-5;-3;-2, nearest, nan, nonfinite=error, ID predefiniti. Destinazione chua.resample.gui20_05.nearest_nan: 6 righe × 2 colonne. Le risposte a -14 e -2 V sono NaN, i quattro valori interni coincidono con il riferimento nearest. I NaN non sono zeri e devono rimanere distinguibili.

Ulteriori due prove, sempre sulla stessa sorgente, griglia -14;-12;-9.1;-4.1;-2: spline con extrapolation=nearest, destinazione chua.resample.gui20_05.spline_nearest; cubic con extrapolation=method, destinazione chua.resample.gui20_05.cubic_method. Entrambe 5×2, scarto massimo 4,44×10⁻¹⁶ mA. L'estrapolazione non è una misura e può diventare inaffidabile lontano dal dominio originale.

### 31.5 Coppie mancanti

![Tavola 110 — Omissione delle coppie non finite ed estrapolazione lineare](immagini/110_resample_omit.jpg)

*Tavola 110 (storica).* (1) Y=r_x; (2–4) griglia uniforme; (5) linear extrapolation; (6) omit; (7) destinazione; (8) sorgente Left Join.

Usare chua.join.gui14.left, 145 righe con 130 mancanti nella variabile r_x. Scegliere X=x, Y=r_x, entrambe in V, uniform, start=-14, stop=-2, step=0.5, method=linear, extrapolation=linear, nonfinite=omit, ID predefiniti, destinazione chua.resample.gui20_05.omit_linear. Il provider usa le 15 coppie finite e pubblica 25 righe × 2 colonne. In questa fixture r_x coincide con x sulle coppie valide: scarto massimo 0 V, compresi i punti estrapolati.

Omit scarta le coppie non finite soltanto dal calcolo, non modifica la sorgente. Può interpolare attraverso gap interni fra i campioni validi: non è una segmentazione automatica né un'imputazione sulla tabella originale. Se il gap rappresenta un'interruzione fisica, preparare segmenti espliciti e non interpolare attraverso l'interruzione senza giustificazione.

### 31.6 Provenienza, schema e rifiuti

La pubblicazione usa il writer canonico v2 con source_dataset_ids, source_variable_ids, producer_module e producer_version=0.23.0; il namespace è module/analysis.dataset_transform. La ricetta JSON in provenance del registro e nel report transform_report.txt contiene unità, binding X/Y, SHA256 della revisione preparata, metodo e policy, conteggi iniziali/validi/omessi, griglia e relativo digest, estremi effettivi e numero di risposte non finite. La lista esplicita è riportata integralmente nel report e le coordinate sono nel Dataset. Il report e il Dataset sono pubblicati insieme. Una revisione sorgente obsoleta viene rifiutata dal writer. Non è una ricevuta transform.effective: questo sottostep combina due API pubbliche già esistenti, senza introdurre un nuovo ID CORE Dataset Transform. Le ricevute statistiche attive della sorgente non sono copiate come se fossero valide per la nuova griglia. Il risultato è dichiarato derived, con politica esplicita di non indipendenza delle osservazioni interpolate e nessuna propagazione automatica di covarianza. Questa versione non impone un nuovo vincolo automatico nei Viewer di fitting per i dati ricampionati.

| Prova negativa | Esito |
|---|---|
| Query esterna, extrapolation=error | Rifiuto CORE Numeric |
| X duplicata nella sorgente | Rifiuto CORE Numeric |
| Coppie non finite, nonfinite=error | Rifiuto CORE Numeric |
| Passo zero | Rifiuto della configurazione |
| Coordinate esplicite duplicate | Rifiuto della configurazione |
| Griglia richiesta oltre 1.000.000 righe | Rifiuto prima della costruzione |
| ID destinazione già esistente | Rifiuto Publication v2, risultato precedente invariato |

Sei casi positivi eseguiti dalla GUI e verificati su HDF5, sette rifiuti (nessun nuovo output parziale), controllo separato di preflight CORE con token volutamente obsoleto e regressione Polar Coordinates byte-identica. Schema, unità, relazione fra variabili, namespace, provenienza e hash delle sorgenti sono stati verificati. La verifica numerica indipendente è effettuata in sola lettura, non produce Dataset. Nessuna modifica CORE.

### 31.7 Limiti

Per questo adattatore è richiesto un conteggio sorgente noto da 2 a 1.000.000 righe; il risultato ha al massimo 1.000.000 righe. La lista esplicita ha al massimo 4096 coordinate e 32768 caratteri. Si tratta di limiti prudenziali dell'interfaccia, non di benchmark o limiti generali di Numeric. Il provider può materializzare le serie in memoria. Questa versione non gestisce ricampionamento simultaneo di tutte le colonne, coordinate con riferimento temporale, anti-aliasing, propagazione della covarianza o ricostruzione delle corrispondenze con gli ordinali originali. Non collaudati sistematicamente float32, massimo numero di righe, tutte le combinazioni metodo/policy o HDF5 come sorgente; l'uscita HDF5 è stata verificata nei sei casi. Il controllo automatico delle dipendenze statistiche nei successivi Viewer richiede un contratto dedicato; non dedurre indipendenza dalle nuove righe. La profilazione CORE rimane un'attività separata.


## 32. Align by Coordinate / Time


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 211 — Align by Coordinate / Time, interfaccia attuale](immagini/211_current_align_by_coordinate.jpg)

*Tavola 211.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: test.align.time.left; source2: test.align.time.right. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.24.0 con micropatch CORE 015. L'operazione align_by_coordinate porta la risposta numerica di un Dataset destro sulle coordinate del Dataset primario (sinistro), conservando l'ordine e il numero delle righe di sinistra. Le due sorgenti possono appartenere a namespace differenti e avere numerosità, ordine e griglie differenti. Non è un accoppiamento per posizione delle righe. Non genera una griglia nuova come Resample Grid. Non è un Join by Key che conserva arbitrariamente tutte le colonne delle due tabelle.

L'adattatore pubblico gxtxt_analysis_align_sources_v1 appartiene alla SCIENTIFIC_ANALYSIS_DEFINITION_API_v1 e legge le colonne canoniche mediante Table Stream v3. Delega il calcolo all'esistente kernel CORE di allineamento con politica strict esplicita; i client storici dell'Analysis Definition mantengono il comportamento precedente. La DATASET_PUBLICATION_API_v2 pubblica il nuovo Dataset e il report con controllo delle revisioni di entrambe le sorgenti. Il modulo configura la ricetta e lo schema, non implementa un proprio algoritmo di allineamento.

![Tavola 111 — Selezione Align by Coordinate / Time](immagini/111_align_operation.jpg)

*Tavola 111 (storica).* (1) Operation = align_by_coordinate; (2) Run / recalculate now.

### 32.1 Sorgenti e configurazione

![Tavola 112 — Due sorgenti in namespace differenti, allineamento esatto](immagini/112_align_exact.jpg)

*Tavola 112 (storica).* (1) ruolo destro; (2–4) ID di X sinistra, X destra, Y destra; (5–6) gruppi opzionali; (7) modalità; (8) origine temporale; (9–12) metodo, tolleranza, estrapolazione, nonfiniti; (13–14) ID output; (15) destinazione; (16) Add source; (17–18) namespace e Dataset sinistro; (19–20) namespace e Dataset destro.

Scegliere Analysis → Dataset Transform, Operation = align_by_coordinate. In Dataset sources selezionare il Dataset primario attraverso Namespace e Dataset ID. Con + Add source aggiungere il secondo ruolo, normalmente source2; scegliere indipendentemente namespace e Dataset ID. Immettere il ruolo destro esatto nel campo Right source role. Le variabili sono indicate mediante Variable ID canonici, non necessariamente mediante intestazioni CSV o label. L'operazione usa solo i due ruoli indicati; non allinea automaticamente altre sorgenti eventualmente presenti. Scegliere due Dataset canonici distinti.

| Campo inglese | Significato |
|---|---|
| Right source role (Align) | Ruolo del Dataset destro; default source2 |
| Left coordinate Variable ID | Coordinata nella sorgente primary |
| Right coordinate Variable ID | Coordinata nella sorgente destra |
| Right response Variable ID | Risposta numerica destra da allineare |
| Left / Right group Variable ID | Vuoti entrambi o entrambi specificati |
| Coordinate mode | coordinate o elapsed_time |
| Elapsed-time origin policy | require_common_origin o confirm_shared_zero, solo nel caso temporale |
| Alignment method | exact, nearest, linear |
| Tolerance (working X unit; blank = none) | Tolleranza finita non negativa; vuoto significa uguaglianza per exact e assenza di limite di distanza per gli altri metodi |
| Extrapolation policy | forbid, nearest o linear, secondo il metodo |
| Nonfinite pairs | error oppure omit |
| Target coordinate output Variable ID | Default target_x |
| Aligned response output Variable ID | Default aligned_y |
| New Dataset ID | ID nuovo libero |

X e Y richiedono variabili reali float32/64 con unità dichiarate; per una grandezza adimensionale indicare 1. In coordinate la X destra è convertita dal CORE nell'unità dichiarata della X sinistra. In elapsed_time l'unità di lavoro è il secondo. Y conserva l'unità dichiarata della risposta destra. Non sono applicate calibrazioni pendenti o trasformazioni di visualizzazione. Non sono ammesse conversioni fra dimensioni fisiche incompatibili.

Premere Run → Run enabled analyses. Il CORE ordina internamente le coordinate di destra necessarie al matching, ma non cambia l'ordine delle righe sinistre. Con gruppi l'operazione avviene separatamente per ogni gruppo. Non vengono sovrascritti i Dataset originali.

### 32.2 Come leggere il risultato

La nuova tabella contiene sette colonne (otto se si usano gruppi). Non vengono copiate le altre colonne sinistre o destre; gli ordinali permettono di risalire alle osservazioni originali.

| Variabile | Tipo | Significato |
|---|---|---|
| target_x (o ID scelto) | float64 | Coordinata sinistra nell'unità di lavoro |
| aligned_y (o ID scelto) | float64 | Risposta destra allineata; NaN se indisponibile |
| target_row_ordinal | uint64 | Riga originale sinistra, base zero |
| source_row_a | int64 | Riga originale destra, base zero; -1 se assente |
| source_row_b | int64 | Secondo nodo di interpolazione; -1 se assente |
| match_status | string | valid, warning oppure unavailable |
| match_reason | string | Motivo dell'avvertimento o dell'indisponibilità, vuoto se valido |
| target_group (solo con gruppi) | dtype originale | Identità del gruppo sinistro |

La risposta deriva dalla X del risultato, come dichiarato nello schema canonico. Un match esatto o nearest ha un solo ordinale destro; un'interpolazione lineare fra nodi distinti ne ha due. Non si assegna fittiziamente un ordinale a una misura inesistente. Warning segnala estrapolazione esplicitamente autorizzata; unavailable conserva la riga, con NaN e -1 negli indici destri. Sono risultati scientifici distinti dal rifiuto dell'intera ricetta per configurazione non valida.

### 32.3 Exact e nearest

Con exact e tolleranza vuota si richiede uguaglianza numerica. Con tolleranza positiva occorre esattamente un nodo nel relativo intervallo. Più nodi compatibili, anche identici, producono ambiguous_match. Exact ammette solo extrapolation=forbid.

Per riprodurre la tavola 112, usare primary=chua.bundle.gui02.wide.exact nel namespace module/analysis.dataset_transform e source2=replicate.Chua_Fig2b_left_calibration.profile nel namespace module/curve.replicate_analysis/studies/Chua_Fig2b_left_calibration. Binding X sinistra=x, X destra=parameter, Y destra=y_mean. Gruppi vuoti, coordinate, require_common_origin (inattivo in coordinate), exact, tolerance vuota, forbid, error, output target_x/aligned_y e destinazione chua.align.gui20_06.exact. Risultato verificato: 200×7, tutte le 200 risposte identiche ai corrispondenti valori y_mean, gli ordinali sinistri e destri da 0 a 199.

![Tavola 113 — Nearest con tolleranza esplicita](immagini/113_align_nearest.jpg)

*Tavola 113 (storica).* (1) nearest; (2) tolleranza 0,015 V; (3) forbid; (4) destinazione.

Nearest sceglie un unico campione con distanza minima. Un pareggio numerico o un duplicato al nodo più vicino è ambiguo: non si sceglie arbitrariamente il primo. La tolleranza limita la distanza; forbid esclude anche le query esterne al dominio del gruppo. Nearest con extrapolation=nearest ammette un punto esterno con warning, rispettando la tolleranza. Non ammette extrapolation=linear.

Ripetere l'esempio precedente con primary=chua.bundle.gui02.wide.tolerance (15 righe), nearest, tolerance=0.015 V, forbid, error, destinazione chua.align.gui20_06.nearest. Risultato 15×7: 7 valid, 7 unavailable/no_match_within_tolerance, 1 unavailable/outside_domain. Tutte le 15 righe rimangono in ordine. Il confronto indipendente ha confermato esattamente le sette risposte disponibili e gli ordinali.

Un ulteriore collaudo ha usato primary=chua.split.full04.member3, X=x, e source2=chua.join.gui14.duplicates, X=x, Y=r_y, entrambi nel namespace module/analysis.dataset_transform, nearest, tolleranza vuota, forbid, error. Destinazione chua.align.gui20_06.ambiguous: 15×7, tutte le 15 righe unavailable/ambiguous_match, perché i nodi più vicini non sono univoci. Non è una pubblicazione fallita e non contiene corrispondenze inventate.

### 32.4 Linear ed estrapolazione

![Tavola 114 — Interpolazione lineare e estrapolazione dichiarata](immagini/114_align_linear.jpg)

*Tavola 114 (storica).* (1) linear; (2) tolleranza 0,15 V; (3) estrapolazione linear; (4) destinazione.

Fra due nodi distinti che delimitano la coordinata q, il kernel valuta

$$
Y(q)=Y_a+\frac{q-X_a}{X_b-X_a}(Y_b-Y_a).
$$

Una corrispondenza esatta univoca usa un solo nodo. Duplicati al nodo esatto o a uno dei due nodi della coppia sono ambigui. Con una tolleranza esplicita la distanza da entrambi i nodi deve rientrare nel limite; non è una tolleranza sulla risposta. Non si interpola fra gruppi.

Per le coordinate esterne al dominio: forbid lascia la riga unavailable/outside_domain; nearest usa il nodo estremo univoco e segnala warning/extrapolated_nearest; linear prolunga l'ultimo o il primo segmento, segnalando warning/extrapolated_linear. I limiti di distanza continuano ad applicarsi. L'estrapolazione non è una nuova misura.

Usare le sorgenti della prova nearest, method=linear, tolerance=0.15 V, extrapolation=linear, nonfinite=error, destinazione chua.align.gui20_06.linear. Le 15 righe comprendono 14 valid e 1 warning/extrapolated_linear. Scarto massimo rispetto al confronto indipendente 8,88×10⁻¹⁶ mA; entrambi gli ordinali dei nodi verificati.

### 32.5 Gruppi e unità differenti

![Tavola 115 — Allineamento isolato per gruppo](immagini/115_align_grouped.jpg)

*Tavola 115 (storica).* (1–2) ID delle chiavi di gruppo; (3) exact; (4) tolleranza 10⁻¹² V; (5–6) sorgenti.

Usare chua.project.gui06.family come primary e chua.units.gui16.scale come source2 (entrambi namespace module/analysis.dataset_transform). X sinistra=x in V, X destra=x in mV, Y destra=y in A. Impostare Left group Variable ID e Right group Variable ID a source_dataset_id, coordinate, exact, tolerance=0.000000000001 V, forbid, error, destinazione chua.align.gui20_06.grouped.

Le chiavi di gruppo devono avere dtype, unità e value_kind identici; possono essere stringhe non vuote o identità numeriche finite. Non vengono convertite o raggruppate per prossimità. Un gruppo assente sul lato destro lascia i punti unavailable/group_not_found. In questa prova la conversione esplicita da mV a V del CORE è precedente al matching; la tolleranza piccola tiene conto degli arrotondamenti della conversione. Output 145×8, tutte le 145 risposte in A identiche ai valori originali selezionati sul lato destro; gruppi e indici verificati. La provenienza del Dataset scalato resta distinta da quella del Dataset primario.

### 32.6 Tempi trascorsi in secondi e millisecondi

Il modo elapsed_time richiede unità compatibili con il tempo. I valori ordinari numerici sono convertiti dal CORE in secondi; il contratto CORE per value_kind=elapsed_time espone già i secondi canonici, quindi non li si riscalerebbe in base all'unità di origine. Questo secondo caso (HMS) non è stato collaudato separatamente nella nuova GUI.

require_common_origin richiede la stessa origine non vuota dichiarata in entrambi i Dataset. confirm_shared_zero permette di confermare esplicitamente uno zero comune solo quando entrambe le origini sono assenti; non rende automaticamente confrontabili due misure effettuate in momenti diversi. I timestamp assoluti o le origini differenti richiedono una normalizzazione esplicita precedente. L'origine è documentata nella ricetta; questa versione non la materializza come timestamp o come nuovo campo time_origin dello schema. Per ulteriori allineamenti temporali verificare quindi nuovamente le origini.

Per il collaudo sono stati preparati due piccoli file di input sintetici, importati dalla pagina Acquisition con Generic CSV dataset import, contract table.generic, Header rows=1, delimiter auto. Non sono risultati di calcoli esterni e non rappresentano misure sperimentali. Contenuto del primo file align_time_left.csv:

```csv
time,V
3,13
0,10
1,11
2,12
4,14
```

Contenuto del secondo file align_time_right.csv:

```csv
time,V
0,10
2000,14
4000,18
```

Assegnare Dataset ID test.align.time.left e test.align.time.right. Prima di Import, premere Variables per ciascuna sorgente. Impostare Canonical name=time, Unit=s per il primo e ms per il secondo, Semantic role=elapsed_time; seconda colonna Canonical name=signal, Unit=V, Semantic role=voltage. Importare nella Sessione di prova. Il CORE ha assegnato gli ID v0001 e v0002 e il namespace module/acq.generic_csv; verificare gli ID canonici effettivi nel proprio Dataset.

![Tavola 116 — Allineamento di tempi trascorsi con zero condiviso dichiarato](immagini/116_align_time.jpg)

*Tavola 116 (storica).* (1–3) ID canonici; (4) elapsed_time; (5) confirm_shared_zero; (6) linear; (7) tolleranza 2 s; (8–9) ID delle due risposte; (10) destinazione; (11–12) Dataset importati.

Selezionare i due Dataset come nella tavola 116, X sinistra=v0001, X destra=v0001, Y destra=v0002, gruppi vuoti, elapsed_time, confirm_shared_zero, linear, tolerance=2 s, forbid, error, output time_s/aligned_signal e destinazione chua.align.gui20_06.time. Il risultato deve mantenere volutamente l'ordine non crescente di sinistra:

| time_s (s) | aligned_signal (V) | target_row_ordinal | source_row_a | source_row_b |
|---:|---:|---:|---:|---:|
| 3 | 16 | 0 | 1 | 2 |
| 0 | 10 | 1 | 0 | -1 |
| 1 | 12 | 2 | 0 | 1 |
| 2 | 14 | 3 | 1 | -1 |
| 4 | 18 | 4 | 2 | -1 |

Tutte e cinque le righe sono valid. Ripetendo con nearest, tolleranza vuota e nuovo ID chua.align.gui20_06.time_tie, le righe a 3 s e 1 s sono equidistanti dai due nodi vicini: unavailable/ambiguous_match, NaN, -1/-1. Le altre tre sono valide. La conversione ms → s e l'ordine sinistro sono stati verificati sui due risultati HDF5. Con require_common_origin sulle stesse sorgenti (origini assenti), l'intera richiesta viene invece rifiutata.

### 32.7 Nonfiniti, ricevuta e rifiuti

error rifiuta coordinate sinistre o coppie destre non finite. omit esclude dal calcolo le coppie destre non finite e conserva gli ordinali originali dei nodi effettivamente utilizzati. Una coordinata sinistra non finita resta indisponibile. L'omissione può attraversare gap: non segmenta automaticamente le acquisizioni. Le chiavi di gruppo mancanti o non finite non sono ammesse.

Esempio omit: primary=chua.bundle.gui02.wide.tolerance, source2=chua.join.gui14.left, X sinistra=x, X destra=x, Y destra=r_x, coordinate, linear, tolleranza vuota, extrapolation=linear, nonfinite=omit, ID predefiniti e destinazione chua.align.gui20_06.omit. Delle 145 coppie destre, 130 sono non finite e vengono omesse; 15 sono valide. Risultato 15×7: 14 valid e 1 warning/extrapolated_linear, scarto massimo 1,78×10⁻¹⁵ V. Le righe sinistre sono mantenute, non viene imputato alcun valore nel Dataset originale.

Il report transform_report.txt e la provenance canonica del registro contengono la ricetta, ID delle due sorgenti e variabili, digest SHA256 delle revisioni preparate, metodo, gruppi, unità, origine, tolleranza e conteggi. Publication v2 controlla entrambi i token di revisione. La micropatch 018 introduce la cattura opt-in delle revisioni per tutti i ruoli dinamici, senza cambiare il formato Manifest. L'output è table.generic, pubblicato nel namespace module/analysis.dataset_transform, con producer_version=0.24.0. La risposta è derivata: nessuna indipendenza statistica implicita, copia di binding statistici attivi o propagazione automatica delle incertezze. Non è introdotto un nuovo blocco automatico del fitting dei risultati allineati.

| Prova negativa dalla GUI | Esito |
|---|---|
| Coordinate V e mA | Rifiuto: unità incompatibili |
| Coppie destre non finite con error | Rifiuto |
| Solo uno dei due gruppi indicato | Rifiuto |
| Exact con estrapolazione linear | Rifiuto |
| Tensione usata in modalità elapsed_time | Rifiuto |
| Origini temporali non dichiarate con require_common_origin | Rifiuto |

Nessuna pubblicazione parziale. Un test separato dell'API CORE, non Run scientifico GUI, ha verificato il rifiuto di una revisione destra volutamente obsoleta. Test mirati del kernel hanno verificato anche nodi duplicati in linear, gruppo assente e comportamento storico nearest. La regressione dalla GUI Resample Grid ha restituito le stesse 34 coppie HDF5, senza variazioni numeriche. Tutte le sorgenti di prova conservano gli SHA256 precedenti ai Run.

### 32.8 Limiti

La versione attuale produce una sola risposta allineata alla volta. Le altre colonne non sono propagate automaticamente; sono disponibili gli ordinali per ricostruire le relazioni mediante trasformazioni esplicite. Sono richiesti conteggi noti da 1 a 1.000.000 righe per sorgente, ma il prodotto delle numerosità non deve superare 50.000.000 (esiste anche un limite sul lavoro di raggruppamento). Il kernel attuale non è un algoritmo ottimizzato per grandi Dataset e le serie possono essere materializzate in memoria; il limite è prudenziale, non un benchmark. La profilazione CORE è separata.

Sono stati collaudati otto risultati HDF5 con sorgenti CSV, sei rifiuti e controlli mirati CORE. Non sono stati verificati sistematicamente HDF5 in ingresso, float32, tutte le combinazioni metodo/policy, gruppi numerici estremi, timestamp assoluti, HMS o origini dichiarate. Non viene eseguito un riallineamento automatico per ritardo fisico o cambio d'origine; queste funzioni richiedono contratti espliciti. La scelta dei campi rimane testuale e la revisione contestuale della GUI è prevista nello step 21.

 
## 33. Add Identifiers — lineage nativo


**Configurazione nell’interfaccia 0.38.0 — row_index.**

![Tavola 212 — Add Identifiers — row_index, interfaccia attuale](immagini/212_current_add_identifiers.jpg)

*Tavola 212.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.align.gui20_06.time_tie. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


**Configurazione nell’interfaccia 0.38.0 — native_lineage.**

![Tavola 213 — Add Identifiers — native_lineage, interfaccia attuale](immagini/213_current_add_identifiers_native.jpg)

*Tavola 213.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: test.identifiers.extreme.hdf5. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.25.0 sulla P012-algebra con MP020. L'operazione GUI add_identifiers configura la ricetta pubblica DATASET_TRANSFORM_API_v1 project_variables con include_lineage=1 e lineage_prefix. Non è un nuovo algoritmo o ID CORE. Il CORE legge la tabella canonica e pubblica il risultato, mantenendo l'ordine originale e tutte le variabili tabellari abilitate. Non avvengono ordinamento, filtraggio, interpolazione o modifica della sorgente.

La prima implementazione (0.25.0) copriva il solo lineage nativo. Dalla 0.26.0, con MP022, scegliere Identifier mode = native_lineage per ripetere queste prove; row_index aggiunge invece una sola colonna e permette base zero oppure uno (sezione 33.8).

![Tavola 117 — Selezione Add Identifiers](immagini/117_identifiers_operation.jpg)

*Tavola 117 (storica).* (1) Operation = add_identifiers; (2) Run / recalculate now.

### 33.1 Configurazione e significato degli identificativi

Scegliere Analysis → Dataset Transform. Selezionare add_identifiers, una sola sorgente primaria attraverso Namespace e Dataset ID, un prefisso libero e un nuovo Dataset ID. I campi appartenenti alle altre operazioni non partecipano alla ricetta.

![Tavola 118 — Configurazione per una famiglia di curve](immagini/118_identifiers_family.jpg)

*Tavola 118 (storica).* (1) prefisso rowid_; (2) contratto preserve; (3) nuovo Dataset ID; (4–5) namespace e sorgente.

| Campo inglese | Significato |
|---|---|
| Identifier mode | native_lineage (default): sei colonne di provenienza; row_index: indice isolato (sezione 33.8) |
| Identifier prefix (zero-based native row lineage) | Prefisso comune dei sei nuovi ID; default rowid_ |
| Output contract (Add Identifiers) | preserve usa il contratto canonico sorgente; table.generic richiede esplicitamente una tabella generica |
| New Dataset ID | Nuovo ID libero nella Sessione |

Il prefisso deve essere non vuoto e tutti i sei ID generati devono essere validi e assenti nella tabella risultante. Non si sovrascrivono gli identificativi precedenti. Con prefisso rowid_:

| Nuova colonna | Tipo | Significato |
|---|---|---|
| rowid_member_id | string | member1: ruolo della sorgente unica di questa ricetta |
| rowid_source_dataset_id | string | ID canonico della sorgente immediata |
| rowid_source_sha256 | string | SHA-256 canonico della sorgente immediata |
| rowid_source_row_ordinal | int64 | Ordinale originale della riga, base zero |
| rowid_source_x_variable_id | string | Vuoto in questa ricetta tabellare completa |
| rowid_source_y_variable_id | string | Vuoto in questa ricetta tabellare completa |

L'identità è contestuale al Dataset e alla sua revisione (ID, hash canonico e ordinale). Non è un identificatore universale di una persona, campione o misura. La numerazione è globale alla tabella immediata, non riparte per ogni member_id della famiglia. Lo stesso contenuto sorgente e la stessa ricetta producono gli stessi identificativi. Se si ordina o si estrae una sorgente e si applica Add Identifiers al nuovo Dataset, la nuova colonna identifica le righe del Dataset derivato, non quelle della sorgente remota originale. Gli eventuali ordinali storici rimangono nelle colonne precedenti.

### 33.2 Famiglia di curve

Usare chua.fig2b.calibration_family.manual_example, 145×12, nel namespace module/analysis.dataset_transform. Impostare prefix=rowid_, contract=preserve e destinazione chua.identifiers.gui20_07.family. Premere Run → Run enabled analyses. Il risultato contiene 145 righe × 18 colonne, contratto curve_family.table. Le variabili member_id, source_dataset_id, source_row_ordinal e gli altri riferimenti dei dieci membri rimangono invariati. Le sei nuove colonne descrivono il Dataset immediato nel suo complesso. Gli ordinali rowid_source_row_ordinal sono gli interi esatti da 0 a 144. Il campo rowid_member_id è sempre member1 e non sostituisce il member_id scientifico.

Ripetere la stessa configurazione con destinazione chua.identifiers.gui20_07.repeat. La prova ha restituito un CSV identico byte per byte al primo, compresi gli ordinali e le impronte delle sorgenti.

### 33.3 Identificativi già presenti e lineage logaritmico

![Tavola 119 — Nuovo prefisso su un Dataset logaritmico](immagini/119_identifiers_log.jpg)

*Tavola 119 (storica).* (1) trace_; (2) table.generic; (3) destinazione; (4) sorgente.

Selezionare chua.log.gui20_02.single (14×14), prefix=trace_, table.generic e destinazione chua.identifiers.gui20_07.log. Le 14 righe × 20 colonne conservano i precedenti source_row_ordinal e log_source_row_ordinal uint64, la variabile ln_voltage e la ricevuta transform.logarithm_lineage, verificata identica. I nuovi ordinali descrivono questa tabella di 14 righe, da 0 a 13. Non confondere gli ordinali di provenienza con la nuova numerazione.

### 33.4 Valori mancanti e tipi interi

La prova su chua.join.gui14.left, 145×8, prefix=id_, preserve, destinazione chua.identifiers.gui20_07.missing, produce 145×14. I mancanti delle colonne destre restano NaN o stringhe vuote secondo lo schema originale: non vengono riempiti, eliminati o trasformati in zero.

![Tavola 120 — Sorgente HDF5 con interi e stati di corrispondenza](immagini/120_identifiers_typed.jpg)

*Tavola 120 (storica).* (1) typed_; (2) destinazione; (3) sorgente.

Usare chua.align.gui20_06.time_tie, prefix=typed_, preserve, destinazione chua.identifiers.gui20_07.typed. La sorgente HDF5 contiene cinque righe, coordinate temporali non ordinate, due risposte NaN, target_row_ordinal uint64, source_row_a/b int64 (con -1 come sentinella) e stati/motivi stringa. Il nuovo risultato contiene 5×13. Storage Auto del CORE ha scelto CSV, non HDF5. Sono stati verificati tutti i valori tipizzati, compresi -1 e gli stati di indisponibilità; gli ordinali nuovi sono 0–4. Il caso degli interi oltre 2^53 è verificato separatamente nella sezione 33.6.

### 33.5 Profilo statistico in un altro namespace

![Tavola 121 — Profilo delle repliche, namespace indipendente](immagini/121_identifiers_statistics.jpg)

*Tavola 121 (storica).* (1) id_; (2) destinazione; (3–4) namespace di studio e Dataset.

Usare replicate.Chua_Fig2b_left_calibration.profile nel namespace module/curve.replicate_analysis/studies/Chua_Fig2b_left_calibration, prefix=id_, table.generic e destinazione chua.identifiers.gui20_07.statistics. Risultato 200×46, tutte le 40 variabili originali conservate con schema, valori e unità verificati. Il CORE adotta una politica prudenziale per i binding statistici in presenza di include_lineage: archivia le ricevute originali in transform.statistical_binding_lineage e non le ripubblica come analysis.statistical_results attivi. Quindi l'aggiunta degli identificativi non ricalcola l'incertezza e non certifica un nuovo binding statistico attivo. I dati e le ricevute sorgente restano disponibili. Non interpretare la tabella derivata come un nuovo risultato inferenziale.

### 33.6 Conservazione degli interi a 64 bit

![Tavola 122 — Sorgente HDF5 con interi estremi](immagini/122_identifiers_extreme.jpg)

*Tavola 122 (storica).* (1) exact_; (2) preserve; (3) destinazione; (4–5) namespace e Dataset sorgente.

La prova impiega test.identifiers.extreme.hdf5 nel namespace module/analysis.python_script, pubblicato mediante un normale Script Job con DATASET_PUBLICATION_API_v2, esclusivamente per preparare una sorgente di collaudo con tipi espliciti. L'importazione CSV ordinaria aveva attribuito float64 alle colonne numeriche: non costituisce una prova della conservazione degli interi tipizzati. L'operazione scientifica Add Identifiers è stata eseguita dalla GUI, non dallo script di preparazione.

Con prefix=exact_, contract=preserve e destinazione chua.identifiers.gui20_07.extreme, il CORE pubblica un CSV 4×8 in Storage Auto. Le prime due colonne conservano rispettivamente int64 e uint64 e l'unità originale 1. I valori osservati sono esattamente quelli attesi:

| signed_id (int64) | unsigned_id (uint64) | exact_source_row_ordinal (int64) |
|---|---|---|
| -9223372036854775808 | 0 | 0 |
| -9007199254740993 | 9007199254740993 | 1 |
| 9007199254740993 | 9223372036854775808 | 2 |
| 9223372036854775807 | 18446744073709551615 | 3 |

Nessuna conversione a float64, nessuna perdita di precisione negli otto valori provati. Gli SHA-256 della sorgente prima e dopo sono identici e il lineage riporta il suo ID e digest canonici. La prova riguarda questi valori e questa combinazione di storage, non tutti i possibili formati e Dataset.

### 33.7 Collaudo e limiti

Sei casi positivi da GUI, due rifiuti atomici: riuso di rowid_ sulla famiglia già dotata di quel prefisso e prefisso non valido contenente uno spazio. Le sei tabelle risultanti sono state verificate integralmente mediante confronti in sola lettura dei dati tipizzati, schema, ordine, namespace, SHA-256 e ordinali. Ripetizione della ricetta della famiglia byte-identica. Regressione Align by Coordinate / Time: 200×7 HDF5, valori e dtype identici. Le sorgenti sono inalterate. I file CORE e i manifesti matematici controllati sono invariati; nessuna nuova micropatch.

Limiti del collaudo originario 0.25.0: la modalità nativa aggiunge sei colonne con ordinale a base zero. Il completamento della modalità indice isolato è documentato nella sezione successiva. Non sono stati verificati sistematicamente grandi Dataset, output HDF5, variabili disabilitate o coordinate uniformi. La revisione contestuale della GUI resta allo step 21.


### 33.8 Indice isolato — base zero e base uno (0.26.0, MP022)

Nella stessa operazione add_identifiers scegliere Identifier mode = row_index. Non si aggiungono le sei colonne di lineage: il CORE aggiunge soltanto la variabile ausiliaria richiesta, di tipo uint64 e unità 1. Il suo valore è l'ordinale intero della riga della sorgente immediata più la base esplicitamente selezionata. Non si ordina per valore, non si rinumerano i precedenti identificativi e non si converte l'indice in virgola mobile. La ricetta e la provenienza conservano ID, base e revisione della sorgente.

![Tavola 123 — Indice isolato a base zero](immagini/123_identifiers_index0.jpg)

*Tavola 123 (storica).* (1) row_index; (2) Row index Variable ID = row_number; (3) Index base = 0; (4) preserve; (5) nuovo Dataset ID; (6–7) namespace e sorgente.

Usare la stessa sorgente HDF5 tipizzata della sezione 33.6 (test.identifiers.extreme.hdf5, namespace module/analysis.python_script). Destinazione chua.identifiers.gui20_07.index0. Il risultato CSV 4×3, pubblicato dalla GUI, contiene i valori esatti:

| signed_id (int64) | unsigned_id (uint64) | row_number (uint64, unità 1) |
|---|---|---|
| -9223372036854775808 | 0 | 0 |
| -9007199254740993 | 9007199254740993 | 1 |
| 9007199254740993 | 9223372036854775808 | 2 |
| 9223372036854775807 | 18446744073709551615 | 3 |

![Tavola 124 — Indice isolato a base uno](immagini/124_identifiers_index1.jpg)

*Tavola 124 (storica).* (1) row_index; (2) sample_number; (3) Index base = 1; (4) preserve; (5) nuovo Dataset ID; (6–7) namespace e sorgente.

Per osservare la conservazione dell'ordine, usare chua.align.gui20_06.time_tie nel namespace module/analysis.dataset_transform, destinazione chua.identifiers.gui20_07.index1. La sorgente contiene cinque righe non ordinate per tempo e risposte mancanti. Il risultato 5×8 conserva tutte le sette colonne originarie, e aggiunge sample_number a base uno:

| time_s | aligned_signal | target_row_ordinal | sample_number |
|---|---|---|---|
| 3 | NaN | 0 | 1 |
| 0 | 10 | 1 | 2 |
| 1 | NaN | 2 | 3 |
| 2 | 14 | 3 | 4 |
| 4 | 18 | 4 | 5 |

Sono conservati anche source_row_a, source_row_b, match_status e match_reason, non mostrati nella tabella per brevità. Nessun riempimento dei mancanti. La ripetizione con destinazione chua.identifiers.gui20_07.index1repeat è risultata byte-identica. Il prefisso è ignorato in row_index; ID e base sono ignorati in native_lineage. Il nuovo ID deve essere valido e libero. Le prove GUI con ID signed_id già presente e con ID non valido bad name sono state rifiutate senza pubblicazione parziale. Le prove mirate dell'API pubblica hanno rifiutato base 2, selezione di un sottoinsieme, combinazione con include_lineage, più sorgenti e operazione diversa da project_variables.

La modalità precedente native_lineage è stata ripetuta sul caso degli interi estremi con prefix exact_: CSV byte-identico alla versione 0.25.0. Entrambe le sorgenti HDF5 hanno SHA-256 invariato. Confronti in sola lettura di tutti i valori tipizzati, schema, unità, ordine, namespace e ricetta hanno dato esito positivo. La MP022 estende il CORE; non è una correzione di risultati precedenti. Nessuna pubblicazione intermedia né calcolo locale nel modulo. I vecchi binding statistici non costituiscono automaticamente nuovi risultati inferenziali. Il perimetro di accettazione 20.07 è completato. Restano fuori dal collaudo sistematico grandi Dataset, output HDF5, variabili disabilitate e coordinate uniformi; nessuna regressione globale.


## 34. Lag / Lead Columns


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 214 — Lag / Lead Columns, interfaccia attuale](immagini/214_current_lag_lead.jpg)

*Tavola 214.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.align.gui20_06.time_tie. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.27.0 con MP023. L'operazione GUI lag_lead utilizza DATASET_TRANSFORM_API_v1, project_variables con options.lag_lead. Il CORE conserva le righe e le colonne tabellari abilitate della sorgente e aggiunge tre variabili. Il modulo non calcola localmente i valori, non produce Dataset intermedi e non esporta i dati per modificarli.

### 34.1 Significato dell'offset

Indicando con i l'ordinale della riga nel gruppo (o nell'intera tabella se global) e con k l'offset firmato, il valore risultante alla riga i è quello della sorgente alla posizione i − k, se quella posizione esiste. k positivo realizza un lag; k negativo realizza un lead. L'unità dell'offset è il numero di righe, non un intervallo di tempo. Su una griglia temporale irregolare non equivale a un ritardo temporale costante. Nessun ordinamento implicito, interpolazione o spostamento circolare. Se occorre un ordine diverso, preparare prima esplicitamente la tabella.

Le tre nuove colonne sono: il valore spostato, con dtype e unità della variabile sorgente e senza nuovo ruolo di coordinata; un booleano row exists; un ordinale int64 a base zero, riferito alla sorgente immediata, con -1 se la riga non esiste. La maschera non certifica che la misura sia finita: un NaN presente in una riga reale rimane NaN con maschera vera. La scelta masked è esplicita nella ricetta. Ai bordi il valore è NaN per float, stringa vuota per string e zero per interi o booleani. Questi sono esclusivamente segnaposto non validi quando row exists è falso, non misure sostitutive. Prima di analizzare i dati derivati, selezionare le righe valide (e applicare separatamente il criterio sui valori mancanti). Non è dichiarato un filtraggio automatico da parte di tutti i consumer.

### 34.2 Lag globale su una tabella con NaN

![Tavola 125 — Configurazione del lag globale](immagini/125_lag_global.jpg)

*Tavola 125 (storica).* (1) variabile aligned_signal; (2) offset 1; (3) scope global; (4) gruppo vuoto; (5) masked; (6–8) ID delle tre nuove variabili; (9) nuovo Dataset ID; (10–11) namespace e sorgente.

In Analysis → Dataset Transform selezionare Operation = lag_lead, sorgente chua.align.gui20_06.time_tie nel namespace module/analysis.dataset_transform e destinazione chua.laglead.gui20_08.lag. Impostare i campi come nella tavola 125. Premere Run → Run enabled analyses. Il risultato CSV 5×10 mantiene tutte le sette colonne originarie in ordine. Il report e il manifest canonico contengono offset, scope, ID, policy e riferimenti alla revisione sorgente. La tabella seguente mostra la coordinata, la risposta originale e le tre colonne aggiunte; le altre colonne originali rimangono nel Dataset.

| time_s | aligned_signal | signal_lag | lag_exists | lag_ordinal |
|---|---|---|---|---|
| 3 | NaN | NaN | 0 | -1 |
| 0 | 10 | NaN | 1 | 0 |
| 1 | NaN | 10 | 1 | 1 |
| 2 | 14 | NaN | 1 | 2 |
| 4 | 18 | 14 | 1 | 3 |

Le prime due righe hanno lo stesso valore NaN nella nuova colonna, ma semantica diversa: nella prima il campione precedente non esiste, nella seconda esiste ed è mancante. L'ordine temporale 3, 0, 1, 2, 4 non viene modificato.

### 34.3 Lead su interi uint64

![Tavola 126 — Lead di un intero esatto a 64 bit](immagini/126_lead_uint64.jpg)

*Tavola 126 (storica).* (1) unsigned_id; (2) offset -1; (3) global; (5) masked; (6–8) next_id, next_exists, next_ordinal; (9) destinazione; (10–11) sorgente HDF5 tipizzata.

Usare test.identifiers.extreme.hdf5 nel namespace module/analysis.python_script, già preparata nella sezione 33.6. Destinazione chua.laglead.gui20_08.lead. Risultato 4×5, CSV in Storage Auto:

| unsigned_id | next_id (uint64) | next_exists | next_ordinal |
|---|---|---|---|
| 0 | 9007199254740993 | 1 | 1 |
| 9007199254740993 | 9223372036854775808 | 1 | 2 |
| 9223372036854775808 | 18446744073709551615 | 1 | 3 |
| 18446744073709551615 | 0 | 0 | -1 |

Lo zero dell'ultima riga è un segnaposto invalidato, non un ritorno al primo campione. Il massimo uint64 è stato conservato esattamente nella terza riga. Anche la colonna signed_id originale conserva tutti gli interi. Un'altra prova con offset +10 sulla sorgente di quattro righe (signed_id, destinazione chua.laglead.gui20_08.beyond) ha prodotto quattro maschere false e ordinali -1, senza eliminare o avvolgere alcuna riga.

### 34.4 Lag indipendente per membro di una famiglia

![Tavola 127 — Lag di due campioni entro ogni membro](immagini/127_lag_grouped.jpg)

*Tavola 127 (storica).* (1) y; (2) offset 2; (3) by_group; (4) member_id; (5) masked; (6–8) y_lag, y_exists, y_ordinal; (9) destinazione; (10–11) sorgente.

Usare chua.fig2b.calibration_family.manual_example, 145×12, namespace module/analysis.dataset_transform, destinazione chua.laglead.gui20_08.group. Il risultato conserva il contratto curve_family.table e aggiunge tre colonne (145×15). Le prime due righe di ciascuno dei dieci membri non hanno un campione precedente a distanza due: 20 maschere false e 125 vere. Ogni riga valida punta a una riga dello stesso member_id. Il controllo indipendente ha verificato valori, unità e ordinali, senza riorganizzare i membri.

### 34.5 Gruppi intercalati e stringhe

![Tavola 128 — Lead per gruppi intercalati](immagini/128_lead_interleaved.jpg)

*Tavola 128 (storica).* (1) match_reason; (2) -1; (3) by_group; (4) match_status; (5) masked; (6–8) next_reason, next_exists, next_ordinal; (9) destinazione; (10–11) sorgente.

Usare chua.align.gui20_06.time_tie, destinazione chua.laglead.gui20_08.interleaved. Il raggruppamento non richiede contiguità: si usa la sottosequenza originale di ciascun valore di match_status. Le righe di unavailable sono 0 e 2; quelle di valid sono 1, 3 e 4. Gli ordinali lead osservati sono 2, 3, -1, 4, -1. La riga 1 riceve una stringa vuota realmente presente nella riga 3, quindi ha maschera vera; la riga 2 ha invece una stringa vuota di bordo e maschera falsa. Le stringhe originali e l'ordine non cambiano. Un gruppo deve essere una chiave esatta stringa non vuota, intera o booleana; le chiavi float e mancanti sono rifiutate.

### 34.6 Collaudo e limiti

Cinque pubblicazioni GUI controllate integralmente in sola lettura (dati tipizzati, schema, unità, ordine, namespace, recipe, maschere e ordinali). Tre richieste GUI rifiutate senza pubblicazione parziale (collisione, gruppo float, offset zero). Dieci rifiuti pubblici in preflight, compresi gruppo mancante/vuoto, ID duplicati, wrap, offset non ammesso, sorgenti multiple e selezioni. Regressione Add Identifiers: indice isolato a base zero identico byte per byte alla versione 0.26.0. Tutte le tre sorgenti dei cinque casi hanno SHA-256 invariato. Il CORE usa l'indice posizionale SQLite già disk-backed; i gruppi usano un indice aggiuntivo. Non è stato svolto un benchmark.

Una sola variabile spostata per ricetta; per più colonne si possono usare ricette successive. Non si trasformano automaticamente le covarianze o i binding statistici in nuovi risultati inferenziali. Il riferimento alla riga sorgente e la ricetta esplicita sono registrati nel CORE. La propagazione delle ricevute pregresse di smoothing, baseline e log è predisposta (il log spostato non è dichiarato invertibile), ma non è stata collaudata sistematicamente con questi cinque Dataset. Non sono stati verificati tutti i dtype, le chiavi di gruppo numeriche, grandi Dataset, output HDF5, variabili disabilitate o coordinate uniformi. La revisione contestuale dei campi GUI resta allo step 21; non considerare questo un collaudo globale.


## 35. Missing Values


**Configurazione nell’interfaccia 0.38.0 — fill_constant.**

![Tavola 215 — Missing Values — fill_constant, interfaccia attuale](immagini/215_current_missing_values.jpg)

*Tavola 215.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: test.missing.nonfinite.hdf5. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.28.0 con MP024. L'operazione GUI missing_values riusa i predicati tabellari del CORE, mediante DATASET_TRANSFORM_API_v1. Il modulo configura una sola ricetta; non legge o modifica localmente i valori. Il Dataset di origine non viene sovrascritto. L'operazione riguarda una variabile e un criterio esplicitamente selezionati; per altre variabili o criteri usare ricette successive.

### 35.1 Criteri e azioni

| Matching policy | Significato |
|---|---|
| nonfinite | NaN, celle numeriche mancanti rappresentate come NaN, +Inf e -Inf; solo float32/64 |
| nan_or_missing | NaN o mancante numerico; non include gli infiniti |
| infinite | +Inf e -Inf; non include NaN |
| empty_text | Stringa di lunghezza zero, non spazi o altri caratteri; solo string |
| mask_false | Maschera bool indicata dall'utente, falsa nella riga; non testa la finitezza del valore |

Per i dati canonici numerici non si presume di distinguere una cella originariamente vuota da un NaN se entrambi sono rappresentati come NaN. Gli interi non hanno un valore NaN nativo: utilizzare una maschera booleana quando è presente una convenzione di invalidità. Non inferire valori mancanti da zeri o da altri valori sentinella non dichiarati.

| Action | Nuovo risultato |
|---|---|
| drop_missing | Esclude righe che soddisfano il criterio; output table.generic |
| keep_missing | Mantiene righe che soddisfano il criterio; output table.generic |
| flag | Mantiene tutte le righe e aggiunge flag bool |
| fill_constant | Mantiene tutte le righe, aggiunge valore ausiliario sostituito e flag bool |

Tutte le azioni aggiungono un ordinale originale uint64, base zero e unità 1. I campi flag/replacement/filled value si applicano soltanto alle azioni pertinenti. Il flag vero significa che il criterio selezionato ha riconosciuto una riga, anche se la sostituzione è stata applicata. Non certifica la validità universale della misura. L'ordine originale è preservato. Le selezioni senza righe risultanti sono rifiutate dal contratto di pubblicazione della trasformazione.

### 35.2 Preparazione della sorgente di collaudo

La sorgente test.missing.nonfinite.hdf5 nel namespace module/analysis.python_script è stata preparata tramite un normale Script Job nativo con DATASET_PUBLICATION_API_v2, esclusivamente per creare una fixture tipizzata. Job script-20261202T162431Z-150794-1796228671236791, stato COMPLETED. Nessuna trasformazione è stata eseguita dallo script. Le sei righe HDF5 sono state verificate in sola lettura:

| Ordinale | signal (float64, V) | signal32 (float32, mA) | sample_id (uint64) |
|---|---|---|---|
| 0 | NaN | NaN | 0 |
| 1 | +Inf | 1 | 9007199254740993 |
| 2 | -Inf | +Inf | 9223372036854775808 |
| 3 | -0.0 | 2 | 18446744073709551615 |
| 4 | 3.5 | -Inf | 4 |
| 5 | +0.0 | -0.0 | 5 |

### 35.3 Eliminare o mantenere righe

![Tavola 129 — Esclusione dei valori non finiti](immagini/129_missing_drop.jpg)

*Tavola 129 (storica).* (1) signal; (2) drop_missing; (3) nonfinite; (4–7) campi non applicabili; (8) retained_row; (9) nuovo Dataset ID; (10–11) namespace e sorgente.

In Analysis → Dataset Transform scegliere Operation = missing_values, selezionare la fixture, impostare la tavola 129 e premere Run → Run enabled analyses. Destinazione chua.missing.gui20_09.drop. Il risultato contiene 3×4: si conservano gli ordinali 3, 4 e 5. Il segno di -0.0 è preservato. La riga 4 contiene ancora -Inf nella variabile signal32, perché il criterio è applicato soltanto a signal. Non si presume una pulizia dell'intera tabella.

![Tavola 130 — Selezione delle sole righe infinite](immagini/130_missing_keep_inf.jpg)

*Tavola 130 (storica).* (1) signal; (2) keep_missing; (3) infinite; (8) retained_row; (9) destinazione; (10–11) sorgente.

Destinazione chua.missing.gui20_09.keepinf. Il risultato 2×4 conserva esattamente le righe 1 e 2, contenenti +Inf e -Inf, non la riga NaN. Anche i sample_id sono conservati oltre 2^53.

### 35.4 Flag di NaN senza alterare la tabella

![Tavola 131 — Identificazione dei NaN](immagini/131_missing_flag_nan.jpg)

*Tavola 131 (storica).* (1) signal; (2) flag; (3) nan_or_missing; (7) missing_flag; (8) source_row; (9) destinazione; (10–11) sorgente.

Destinazione chua.missing.gui20_09.flag. Risultato 6×5: il flag è 1 soltanto per l'ordinale 0, mentre +Inf e -Inf rimangono distinti e hanno flag 0. I valori originari restano nella tabella.

### 35.5 Sostituzione esplicita di una colonna float32

![Tavola 132 — Costante esplicita in mA](immagini/132_missing_fill_float.jpg)

*Tavola 132 (storica).* (1) signal32; (2) fill_constant; (3) nonfinite; (5) -12.5; (6) filled_signal; (7) missing_flag; (8) source_row; (9) destinazione; (10–11) sorgente.

Destinazione chua.missing.gui20_09.fillfloat. Risultato 6×6. I tre valori non finiti in signal32 sono sostituiti esclusivamente nella nuova colonna filled_signal, sempre float32 e con unità mA. Il risultato atteso e osservato:

| source_row | signal32 | filled_signal | missing_flag |
|---|---|---|---|
| 0 | NaN | -12.5 | 1 |
| 1 | 1 | 1 | 0 |
| 2 | +Inf | -12.5 | 1 |
| 3 | 2 | 2 | 0 |
| 4 | -Inf | -12.5 | 1 |
| 5 | -0.0 | -0.0 | 0 |

Il valore deve essere finito e dichiarato nelle unità della sorgente. Per float32 si applica una sola conversione al formato rappresentabile, con rifiuto dell'overflow. Il CORE conserva anche il valore effettivo della sostituzione. Per gli interi la costante è letta come intero decimale esatto, non come double, e verificata rispetto ai limiti del dtype. Per bool scegliere esplicitamente 0 o 1; per string una costante non vuota. Nessuna conversione di unità o sostituzione automatica.

### 35.6 Stringhe vuote

![Tavola 133 — Riempimento esplicito di stringhe vuote](immagini/133_missing_fill_text.jpg)

*Tavola 133 (storica).* (1) match_reason; (2) fill_constant; (3) empty_text; (5) NO_DETAIL; (6) filled_reason; (7) empty_flag; (8) source_row; (9) destinazione; (10–11) sorgente.

Sorgente chua.align.gui20_06.time_tie nel namespace module/analysis.dataset_transform. Destinazione chua.missing.gui20_09.filltext, risultato 5×10. Le tre stringhe vuote di match_reason sono sostituite da NO_DETAIL soltanto nella colonna derivata; le due stringhe ambiguous_match sono conservate. Non si cambia lo stato match_status e non si deduce una nuova informazione scientifica. La GUI usa una costante testuale non vuota, senza spazi iniziali o finali significativi (come gli altri campi testuali di configurazione).

### 35.7 Maschera di validità e interi esatti

![Tavola 134 — Sostituzione di un segnaposto identificato dalla maschera](immagini/134_missing_fill_mask.jpg)

*Tavola 134 (storica).* (1) next_id; (2) fill_constant; (3) mask_false; (4) next_exists; (5) 9007199254740995; (6) filled_id; (7) missing_flag; (8) source_row; (9) destinazione; (10–11) sorgente.

Sorgente chua.laglead.gui20_08.lead, capitolo 34. Destinazione chua.missing.gui20_09.filluint. Risultato 4×8. La riga al bordo, con next_exists falso e next_id=0, riceve il valore 9007199254740995 nella colonna derivata, tipo uint64 e unità 1. Le tre altre righe restano immutate; è conservato anche UINT64_MAX.

| source_row | next_id | next_exists | filled_id | missing_flag |
|---|---|---|---|---|
| 0 | 9007199254740993 | 1 | 9007199254740993 | 0 |
| 1 | 9223372036854775808 | 1 | 9223372036854775808 | 0 |
| 2 | 18446744073709551615 | 1 | 18446744073709551615 | 0 |
| 3 | 0 | 0 | 9007199254740995 | 1 |

La maschera originale rimane falsa nella quarta riga: la sostituzione non costituisce una nuova misura valida e non cambia la provenienza del lag/lead. La ricetta esplicita la maschera scelta, che non viene automaticamente ricercata o inventata. I consumer non sono dichiarati capaci di interpretare automaticamente tutti i flag generati: usare il criterio di selezione appropriato prima di elaborazioni scientifiche.

### 35.8 Collaudo e limiti

Sei pubblicazioni GUI controllate integralmente in sola lettura per schema, tipi, unità, valori, ordinamento, flag, ordinali, namespace e ricetta; quattro rifiuti GUI (policy float su uint64, overflow di uint64, costante non dichiarata, collisione degli ID), senza pubblicazioni parziali. Undici rifiuti mirati in preflight dell'API pubblica, inclusi output vuoto, policy incompatibili, maschera non bool, costante float32 fuori intervallo, non finita, sorgenti multiple e selezioni. Regressione Lag / Lead: risultato byte-identico alla versione 0.27.0. Tre sorgenti con SHA-256 invariato. La fixture di collaudo è un Dataset HDF5 generato in un Job nativo, non una trasformazione eseguita fuori dalla GUI.

Una sola variabile per ricetta. Il nuovo valore è ausiliario, non una nuova misura né una nuova coordinata; la trasformazione non ricostruisce covarianze o statistiche. Le ricevute pregresse di smoothing, baseline e log hanno regole di propagazione (il valore riempito non è dichiarato invertibile come log ratio), ma non sono state collaudate sistematicamente in questa fase. Casi piccoli, input CSV/HDF5, output CSV automatici, float32/64, uint64, stringhe e maschera bool. Non sono stati verificati tutti i dtype/combination, output HDF5, grandi Dataset, colonne disabilitate e coordinate uniformi. Non è stato svolto un benchmark né una regressione globale. La revisione contestuale della GUI resta allo step 21.


## 36. Duplicate Rows


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 216 — Duplicate Rows, interfaccia attuale](immagini/216_current_duplicate_rows.jpg)

*Tavola 216.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: test.duplicates.typed.hdf5. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.29.0 con MP025. La GUI duplicate_rows configura l'opzione omonima di subset_rows nel CORE DATASET_TRANSFORM_API_v1. Il confronto delle chiavi è tipizzato ed esatto; il CORE usa un indice SQLite su tuple binarie non ambigue, senza hash per l'identità delle chiavi. Non si utilizzano join con Dataset distinti, medie, tolleranze o arrotondamenti. Il risultato è sempre un nuovo table.generic, con la tupla originale completa selezionata e due variabili ausiliarie uint64 di unità 1: key_count (molteplicità, inclusa la riga conservata) e retained_row (ordinale della riga nella sorgente immediata, base zero). Nessun Dataset originale viene sovrascritto.

### 36.1 Scelta delle chiavi e politiche

| Campo | Valori e significato |
|---|---|
| Key mode | all_columns: tutte le variabili tabellari abilitate, anche ID e lineage; selected_keys: soltanto le chiavi elencate |
| Key Variable IDs | ID separati da punto e virgola, univoci e presenti nella sorgente; usati soltanto in selected_keys |
| Retention | first: prima occorrenza; last: ultima; error: rifiuta se una chiave si ripete |
| Missing key policy | reject: rifiuta chiavi mancanti; equal: confronta i mancanti per componente; distinct: ogni riga con almeno una componente mancante è distinta |
| Key multiplicity / retained source ordinal | ID nuovi e distinti delle due colonne ausiliarie |

Il CORE mantiene sempre le righe conservate in ordine crescente del loro ordinale originario. Con last l'ordine è dunque quello delle ultime occorrenze, non quello delle prime apparizioni delle chiavi. Se i payload delle occorrenze sono differenti, si conserva esattamente il payload della riga prescelta. Non si combinano i valori delle diverse righe.

Le stringhe si confrontano esattamente, senza normalizzare caratteri, spazi o maiuscole. Gli interi a 64 bit non passano attraverso float64. Per i float, +0 e -0 sono la stessa chiave, mentre il segno dello zero nella riga conservata rimane quello originale; +Inf e -Inf sono valori distinti. NaN (incluse celle numeriche vuote già rappresentate come NaN) e stringa vuota sono chiavi mancanti. Una stringa composta soltanto da spazi non è vuota. Nessuna inferenza da maschere, valori sentinella o zeri.

### 36.2 Sorgente di collaudo

La fixture test.duplicates.typed.hdf5 è stata pubblicata tramite Script Job nativo con DATASET_PUBLICATION_API_v2, Job script-20261202T202708Z-163680-1796243228726045, COMPLETED. Lo script crea esclusivamente i dati di prova; le trasformazioni sono eseguite nella GUI.

La tabella di 14 righe contiene sample_key (uint64, unità 1), label (string), coordinate (float64, s), reading (float64, V), payload_id (int64, unità 1). Nella tabella sottostante A=9007199254740993, B=9007199254740994, C=18446744073709551615. La riga 4 è identica alla riga 0 in tutte le colonne.

| Ordinale | sample_key | label | coordinate | reading | payload_id |
|---|---|---|---|---|---|
| 0 | A | alpha | +0.0 | 10 | -9223372036854775808 |
| 1 | B | alpha | +0.0 | 20 | 1 |
| 2 | A | alpha | -0.0 | 30 | 2 |
| 3 | A | beta | +0.0 | 40 | 3 |
| 4 | A | alpha | +0.0 | 10 | -9223372036854775808 |
| 5 | A | alpha | NaN | 50 | 5 |
| 6 | A | alpha | NaN | 60 | 6 |
| 7 | A | vuota | 1 | 70 | 7 |
| 8 | A | vuota | 1 | 80 | 8 |
| 9 | A | inf | +Inf | 90 | 9 |
| 10 | A | inf | +Inf | 100 | 10 |
| 11 | A | inf | -Inf | 110 | 11 |
| 12 | C | a\|b | 2 | 120 | 12 |
| 13 | C | a | 2 | 130 | 9223372036854775807 |

### 36.3 Chiave composta: prima e ultima occorrenza

![Tavola 135 — Deduplicazione con chiave composta, prima occorrenza](immagini/135_duplicates_first.jpg)

*Tavola 135 (storica).* (1) selected_keys; (2) sample_key;label;coordinate; (3) first; (4) equal; (5–6) key_count, retained_row; (7) destinazione; (8–9) namespace e Dataset sorgente.

In Analysis → Dataset Transform scegliere Operation = duplicate_rows. Selezionare test.duplicates.typed.hdf5 nel namespace module/analysis.python_script, compilare la configurazione della tavola e premere Run → Run enabled analyses. Destinazione chua.duplicates.gui20_10.first. Il risultato contiene 9×7: cinque righe eccedenti rimosse e quattro chiavi ripetute.

![Tavola 136 — Conservare l'ultima occorrenza](immagini/136_duplicates_last.jpg)

*Tavola 136 (storica).* (3) last; (7) chua.duplicates.gui20_10.last. Gli altri parametri sono identici.

Il confronto produce ancora nove chiavi; cambia la riga conservata per quelle ripetute. Le righe di entrambi gli output sono elencate nell'ordine effettivo:

| first: retained_row | key_count | reading (V) | last: retained_row | key_count | reading (V) |
|---|---|---|---|---|---|
| 0 | 3 | 10 | 1 | 1 | 20 |
| 1 | 1 | 20 | 3 | 1 | 40 |
| 3 | 1 | 40 | 4 | 3 | 10 |
| 5 | 2 | 50 | 6 | 2 | 60 |
| 7 | 2 | 70 | 8 | 2 | 80 |
| 9 | 2 | 90 | 10 | 2 | 100 |
| 11 | 1 | 110 | 11 | 1 | 110 |
| 12 | 1 | 120 | 12 | 1 | 120 |
| 13 | 1 | 130 | 13 | 1 | 130 |

Non confrontare le due metà della tabella come se la stessa riga corrispondesse sempre alla medesima chiave: sono due ordinamenti originari distinti. L'ordinale 1 non viene raggruppato con la chiave A: i due interi oltre 2^53 rimangono esatti. Il carattere separatore nella stringa della riga 12 non viene interpretato come separatore di componenti della chiave. +Inf e -Inf non vengono fusi.

### 36.4 Chiavi mancanti distinte

![Tavola 137 — Conservare separatamente le chiavi mancanti](immagini/137_duplicates_missing_distinct.jpg)

*Tavola 137 (storica).* (4) distinct; (7) chua.duplicates.gui20_10.distinct; (3) first.

Le righe 5, 6, 7 e 8 sono tutte mantenute come chiavi distinte. Risultato 11×7, tre righe rimosse, due chiavi ripetute. Gli ordinali conservati sono 0, 1, 3, 5, 6, 7, 8, 9, 11, 12, 13. Con reject la stessa richiesta non genera alcun output, perché la prima chiave mancante si incontra alla riga 5. Il controllo riguarda le chiavi, non le altre colonne.

### 36.5 Tutte le colonne

![Tavola 138 — Deduplicazione della tupla completa](immagini/138_duplicates_all_columns.jpg)

*Tavola 138 (storica).* (1) all_columns; (2) lista vuota; (3) first; (4) equal; (7) chua.duplicates.gui20_10.all.

Usando tutte le colonne, soltanto le righe 0 e 4 coincidono. Le altre differiscono almeno in una componente della tupla. Si conserva la riga 0 con molteplicità due, ottenendo 13×7. La riga 2 è conservata con il valore originale -0.0 della coordinata. Attenzione: su tabelle già dotate di identificativi univoci o ordinali, all_columns può non eliminare righe con dati sperimentali altrimenti identici; in quel caso scegliere esplicitamente le colonne pertinenti.

### 36.6 Rifiuto dei duplicati

![Tavola 139 — Verifica di unicità su interi uint64](immagini/139_duplicates_error_unique.jpg)

*Tavola 139 (storica).* (1) selected_keys; (2) unsigned_id; (3) error; (4) reject; (7) chua.duplicates.gui20_10.unique; (9) test.identifiers.extreme.hdf5.

L'operazione error su una chiave unica conserva tutte le quattro righe, producendo 4×4, con key_count=1 e ordinali 0–3. Con la fixture di chiavi composte ripetute, error invece rifiuta la pubblicazione, segnalando cinque righe eccedenti in quattro chiavi. È una verifica strutturale, non una conferma che le misure siano scientificamente indipendenti.

### 36.7 Collaudo e limiti

Cinque pubblicazioni GUI controllate integralmente in sola lettura: tuple, schema, tipi, unità, molteplicità, ordinali, ordine, namespace e ricetta; tre rifiuti GUI (duplicati in modalità error, chiavi mancanti con reject, collisione di ID) senza pubblicazioni parziali. Undici rifiuti mirati dell'API pubblica. Regressione Missing Values byte-identica alla versione 0.28.0. Tre sorgenti immutate, con digest verificati in fase di collaudo.

Dati di prova piccoli; input HDF5 e output CSV con Storage Auto. Non sono stati verificati sistematicamente tutti i dtype/chiavi, output HDF5, grandi Dataset, colonne disabilitate, coordinate uniformi o ricevute scientifiche ereditate. Nessun benchmark o regressione globale. L'operazione conserva i dati selezionati e non produce una nuova stima scientifica. La revisione contestuale dei campi GUI resta allo step 21.


## 37. Group Rows


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 217 — Group Rows, interfaccia attuale](immagini/217_current_group_rows.jpg)

*Tavola 217.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: test.duplicates.typed.hdf5. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.30.0 con MP026. La GUI group_rows configura l'opzione omonima di project_variables nel CORE DATASET_TRANSFORM_API_v1. Il raggruppamento è strutturale, non statistico. Tutte le righe e le variabili tabellari abilitate della sorgente sono conservate, senza eliminazione, media, somma, interpolazione o modifica dei valori. Il risultato è un nuovo table.generic.

### 37.1 Chiavi, appartenenza e ordinamento

| Campo | Valori e significato |
|---|---|
| Group Rows key Variable IDs | Elenco non vuoto di ID univoci, separati da punto e virgola |
| Group Rows missing key policy | reject: rifiuta NaN/empty; equal: confronta i mancanti per componente; distinct: ciascuna riga con almeno una chiave mancante forma un gruppo proprio |
| Group Rows output order | original: ordine originario; grouped: gruppi contigui, ordinati per ID, stabili internamente |
| Group ID Variable ID | Nuovo ID della variabile di gruppo |
| Group size Variable ID | Nuovo ID della variabile di numerosità |
| Group source ordinal Variable ID | Nuovo ID dell'ordinale della riga sorgente |

I tre ID di destinazione devono essere nuovi e distinti. Tutte le colonne aggiunte hanno tipo uint64 e unità 1. Il CORE usa lo stesso confronto esatto delle tuple di Duplicate Rows: interi esatti anche oltre 2^53, stringhe letterali, +0 e -0 equivalenti come chiave, infiniti confrontati per segno. Il valore originale e il segno dello zero restano invariati. Nessun hash, tolleranza o conversione di unità per confrontare le chiavi. Le celle numeriche vuote e NaN non sono distinte se la rappresentazione canonica coincide.

Il group_id è un intero consecutivo a base zero, assegnato alla prima apparizione della chiave nella sorgente immediata. Non è un ID universale. Il group_size è la numerosità dell'intero gruppo, ripetuta su ogni riga appartenente al gruppo: non sommare tutti i group_size per ottenere il numero di righe. group_source_row identifica esattamente la riga originale, base zero. La scelta dell'ordinamento non modifica appartenenza, ID o numerosità. grouped produce partizioni contigue nella stessa tabella, non file o Dataset separati.

### 37.2 Chiavi composte, ordine originale

![Tavola 140 — Group Rows in ordine originale](immagini/140_groups_original.jpg)

*Tavola 140 (storica).* (1) sample_key;label;coordinate; (2) equal; (3) original; (4–6) group_id, group_size, group_source_row; (7) destinazione; (8–9) namespace e sorgente.

In Analysis → Dataset Transform selezionare Operation = group_rows. Usare test.duplicates.typed.hdf5 nel namespace module/analysis.python_script, già preparata e descritta nella sezione 36.2. Destinazione chua.groups.gui20_11.original. Eseguire Run → Run enabled analyses. Il risultato contiene 14×8, nove gruppi e tutte le 14 righe originali. Le tre righe con ordinali 0, 2 e 4 appartengono al gruppo 0: hanno la stessa chiave, anche se la seconda contiene -0.0 e un payload diverso. L'intero sample_key della riga 1 è distinto e forma il gruppo 1, senza perdita di precisione.

| group_source_row | group_id | group_size |
|---|---|---|
| 0 | 0 | 3 |
| 1 | 1 | 1 |
| 2 | 0 | 3 |
| 3 | 2 | 1 |
| 4 | 0 | 3 |
| 5 | 3 | 2 |
| 6 | 3 | 2 |
| 7 | 4 | 2 |
| 8 | 4 | 2 |
| 9 | 5 | 2 |
| 10 | 5 | 2 |
| 11 | 6 | 1 |
| 12 | 7 | 1 |
| 13 | 8 | 1 |

### 37.3 Partizioni contigue

![Tavola 141 — Raggruppamento contiguo](immagini/141_groups_contiguous.jpg)

*Tavola 141 (storica).* (3) grouped; (7) chua.groups.gui20_11.grouped; gli altri parametri non cambiano.

Le righe del gruppo 0 diventano contigue, ma conservano l'ordine reciproco 0, 2, 4. La sequenza completa degli ordinali risultanti è 0, 2, 4, 1, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13. Il confronto indipendente degli output original e grouped conferma che a ciascun ordinale corrispondono gli stessi ID di gruppo, numerosità e valori originali. Non si ordina numericamente o alfabeticamente per i valori delle chiavi; si ordina per ID di prima apparizione.

### 37.4 Mancanti distinti

![Tavola 142 — Gruppi separati per chiavi mancanti](immagini/142_groups_missing_distinct.jpg)

*Tavola 142 (storica).* (2) distinct; (3) grouped; (7) chua.groups.gui20_11.distinct.

Si ottengono undici gruppi su 14 righe. Le righe 5 e 6 (coordinate NaN) e 7 e 8 (label vuota) formano quattro gruppi singoli; con equal si formavano invece due coppie. I tre valori della chiave completa del gruppo 0 continuano a formare lo stesso gruppo. La politica reject rifiuta la medesima sorgente alla prima chiave mancante (ordinale 5), senza pubblicazione parziale.

### 37.5 Famiglia di curve di Chua

![Tavola 143 — Gruppi corrispondenti ai membri della famiglia](immagini/143_groups_family.jpg)

*Tavola 143 (storica).* (1) member_id; (2) reject; (3) original; (7) chua.groups.gui20_11.family; (8–9) namespace module/analysis.dataset_transform e Dataset chua.fig2b.calibration_family.manual_example.

Usare la famiglia di calibrazione di 145 righe e 12 variabili. Risultato 145×15, dieci gruppi, uno per membro. La colonna originale member_id non è sovrascritta; group_id attribuisce un nuovo identificativo numerico. Tutti gli ordinali e le colonne di lineage della famiglia restano presenti. Le dimensioni dei gruppi corrispondono esattamente al numero di righe di ciascun membro.

### 37.6 Collaudo e limiti

Quattro pubblicazioni GUI controllate integralmente in sola lettura (dati tipizzati, schema, unità, ordine, namespace, appartenenza, numerosità e ordinali). Due rifiuti GUI, per chiave mancante con reject e collisione di ID, senza pubblicazione parziale. Nove rifiuti mirati dell'API pubblica. Regressione Duplicate Rows byte-identica alla versione 0.29.0; tre sorgenti con impronte di integrità immutate. Non viene introdotto alcun nuovo calcolo statistico, né si certifica una nuova misura indipendente. Grouped Aggregation resta distinto.

Input HDF5 e CSV, output CSV automatici, Dataset piccoli. Non collaudati sistematicamente tutti i dtype/chiavi, output HDF5, grandi Dataset, colonne disabilitate, coordinate uniformi o ricevute scientifiche ereditate. Nessun benchmark o regressione globale. La revisione contestuale dei campi GUI resta allo step 21.


## 38. Grouped Aggregation


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 218 — Grouped Aggregation, interfaccia attuale](immagini/218_current_grouped_aggregation.jpg)

*Tavola 218.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: test.duplicates.typed.hdf5. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.31.0 con MP027. La GUI grouped_aggregation produce un nuovo Dataset table.generic con una riga per gruppo. Si distingue da Group Rows, che conserva tutte le righe, e dal modulo Grouped Statistics, già disponibile per statistiche descrittive e grafici per una sola variabile di gruppo. Non viene duplicato il calcolo statistico: il CORE riusa la partizione esatta di Group Rows, NUMERIC_API_v1 (reduce_summary per gruppi con osservazioni finite e statistics con empty_policy=undefined per gruppi interamente esclusi), STATISTICAL_RESULT_SEMANTICS_API_v1 e il piano di addizione del Unit Registry.

### 38.1 Impostazioni e risultato

| Campo | Valori e significato |
|---|---|
| Aggregation key Variable IDs | Una o più variabili chiave, ID distinti separati da punto e virgola |
| Aggregation value Variable ID | Una variabile numerica distinta dalle chiavi |
| Aggregation missing key policy | reject: rifiuta NaN/empty; equal: mancanti equivalenti per componente; distinct: ciascuna riga con almeno una chiave mancante forma un gruppo proprio |
| Aggregation nonfinite value policy | error: rifiuta valori non finiti; omit: esclude dal calcolo, conserva il gruppo e conta le esclusioni |
| Aggregation output Variable ID prefix | Prefisso degli ID generati, per esempio agg_ |

L'ordine dei gruppi è quello della prima apparizione della chiave nella sorgente immediata. Le chiavi sono confrontate mediante lo stesso confronto esatto di Group Rows: tipi interi conservati senza conversione a float64, stringhe letterali, zeri con segno equivalenti nel confronto e infiniti distinti per segno. NaN/cella numerica vuota e testo vuoto seguono la politica dei mancanti. La tabella pubblicata contiene le chiavi originali della prima riga rappresentativa (ruolo ausiliario, non nuovo campionamento delle coordinate) e nove nuove colonne.

| ID con prefisso agg_ | Tipo | Significato |
|---|---|---|
| agg_group_id | uint64, unità 1 | ID consecutivo a base zero |
| agg_n_total | uint64, unità 1 | Righe complessive del gruppo |
| agg_n_valid | uint64, unità 1 | Osservazioni finite della variabile valore |
| agg_n_excluded | uint64, unità 1 | Righe escluse perché non finite |
| agg_sum | float64, unità del valore | Somma delle osservazioni finite |
| agg_mean | float64, unità del valore | Media delle osservazioni finite |
| agg_sum_defined | bool | Somma definita |
| agg_mean_defined | bool | Media definita |
| agg_first_source_row | uint64, unità 1 | Ordinale a base zero della prima riga rappresentativa |

La somma non rappresenta un integrale. I conteggi soddisfano n_total = n_valid + n_excluded. Nessun errore standard, intervallo di confidenza, peso o ipotesi di indipendenza è aggiunto. Se tutte le osservazioni di un gruppo sono escluse, somma e media sono NaN, con entrambi i flag falsi; non si inventa una somma zero. In caso di risultati numerici non finiti dovuti a overflow, i flag seguono lo stato undefined restituito dalla semantica CORE. La riga rappresentativa non è l'unica osservazione contribuente: per ricostruire l'appartenenza usare Group Rows sulla medesima revisione con le stesse chiavi e politica dei mancanti. Il nuovo Dataset non eredita automaticamente risultati statistici riferiti a colonne o osservazioni della sorgente.

### 38.2 Aggregazione con chiave composta

![Tavola 144 — Aggregazione di una chiave composta](immagini/144_aggregation_composite.jpg)

*Tavola 144 (storica).* (1) sample_key;label;coordinate; (2) reading; (3) equal; (4) error; (5) agg_; (6) destinazione; (7–8) namespace e sorgente.

In Analysis → Dataset Transform scegliere Operation = grouped_aggregation. Usare test.duplicates.typed.hdf5 nel namespace module/analysis.python_script, descritto nella sezione 36.2. Destinazione chua.agg.gui20_12.composite. Eseguire Run → Run enabled analyses. Il risultato contiene nove righe e dodici variabili, tre chiavi e nove risultati. Le quattordici osservazioni sono finite per reading; le chiavi possono contenere NaN o testo vuoto perché la politica è equal. Le due chiavi intere adiacenti 9007199254740993 e 9007199254740994 restano distinte.

| Gruppo | n_total | n_valid | Somma (V) | Media (V) |
|---:|---:|---:|---:|---:|
| 0 | 3 | 3 | 50 | 16,666666666666668 |
| 1 | 1 | 1 | 20 | 20 |
| 2 | 1 | 1 | 40 | 40 |
| 3 | 2 | 2 | 110 | 55 |
| 4 | 2 | 2 | 150 | 75 |
| 5 | 2 | 2 | 190 | 95 |
| 6 | 1 | 1 | 110 | 110 |
| 7 | 1 | 1 | 120 | 120 |
| 8 | 1 | 1 | 130 | 130 |

### 38.3 Gruppo privo di osservazioni finite

![Tavola 145 — Gruppo interamente escluso](immagini/145_aggregation_empty_group.jpg)

*Tavola 145 (storica).* (1) match_status;source_row_b; (2) aligned_signal; (3) reject; (4) omit; (6) chua.agg.gui20_12.empty; (7–8) namespace module/analysis.dataset_transform e Dataset chua.align.gui20_06.time_tie.

Le cinque righe della sorgente formano due gruppi. La chiave unavailable, -1 ha due osservazioni non finite e nessuna valida. Il gruppo valid, -1 ha tre osservazioni finite: 10, 14 e 18 V.

| match_status | n_total | n_valid | n_excluded | Somma (V) | Media (V) | Flag somma/media |
|---|---:|---:|---:|---:|---:|---|
| unavailable | 2 | 0 | 2 | NaN | NaN | false/false |
| valid | 3 | 3 | 0 | 42 | 14 | true/true |

Non si elimina il gruppo senza osservazioni finite e non si converte NaN in zero.

### 38.4 Un gruppo con osservazioni finite e non finite

![Tavola 146 — Omissione delle osservazioni non finite](immagini/146_aggregation_omit_nonfinite.jpg)

*Tavola 146 (storica).* (1) source_row_b; (2) aligned_signal; (4) omit; (6) chua.agg.gui20_12.mixed.

Nella stessa sorgente source_row_b vale -1 in tutte le righe. Si ottiene un solo gruppo di cinque righe, tre valide e due escluse: somma 42 V, media 14 V. Il denominatore della media è tre, non cinque. Ripetendo con error la richiesta viene rifiutata, senza Dataset parziale.

### 38.5 Chiavi mancanti distinte

![Tavola 147 — Aggregazione con chiavi mancanti distinte](immagini/147_aggregation_distinct_keys.jpg)

*Tavola 147 (storica).* (1) sample_key;label;coordinate; (2) reading; (3) distinct; (4) error; (6) chua.agg.gui20_12.distinct.

Tornando alla fixture della sezione 38.2, distinct produce undici gruppi dalle stesse quattordici righe. Le quattro righe con NaN o stringa vuota nelle chiavi formano ciascuna un gruppo distinto. La somma totale delle numerosità resta quattordici; somma e media di ciascun gruppo provengono dal provider Numeric. La politica dei mancanti delle chiavi è indipendente dalla politica dei valori non finiti della variabile analizzata.

### 38.6 Contratto e limiti del collaudo

Prima versione deliberatamente circoscritta: una variabile valore per ricetta, fino a 1.000.000 di righe sorgente e 256 gruppi. Sono ammessi float32/64 e interi signed/unsigned fino a 32 bit per la variabile valore; int64 e uint64 sono invece ammessi nelle chiavi, senza perdita di precisione. Per aggregare interi più larghi è necessaria una conversione esplicita, non una conversione implicita potenzialmente inesatta. Le riduzioni Numeric producono float64, non una somma intera a precisione arbitraria. La variabile valore deve avere un'unità lineare esplicita accettata dal piano di addizione del Unit Registry (unità 1 per grandezze adimensionali). Unità assolute affini, unità non lineari o non riconosciute, coordinate temporali assolute e calibrazioni per variabile richiedono normalizzazione esplicita. Una normale variabile numerica con time_reference=elapsed non è una coordinata temporale assoluta.

Quattro pubblicazioni GUI controllate integralmente in sola lettura (chiavi tipizzate, unità, conteggi, somme, medie, flag, ordinamento, ordinali, namespace e ricetta). Due rifiuti GUI, per valore non finito con error e valore uint64, senza pubblicazione parziale. Undici rifiuti mirati dell'API. Regressione Group Rows byte-identica. Due sorgenti HDF5 immutate. Il primo tentativo GUI aveva rifiutato erroneamente un ordinario metadato time_reference=elapsed: il controllo è stato corretto prima di ripetere il collaudo; il log iniziale è conservato. Non è stato svolto un benchmark, né il collaudo sistematico di tutti i tipi di misura, delle unità affini e non lineari, dell'overflow, del limite di gruppi, di grandi Dataset, output HDF5 o ricevute scientifiche ereditate. Grouped Statistics resta disponibile separatamente per il suo perimetro.


## 39. Pivot Long to Wide


**Configurazione nell’interfaccia 0.38.0.**

![Tavola 219 — Pivot Long to Wide, interfaccia attuale](immagini/219_current_pivot_long_wide.jpg)

*Tavola 219.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: test.pivot.sparse.hdf5. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.32.0 con MP028. La GUI pivot_long_wide trasforma una tabella lunga, nella quale ogni riga contiene chiavi e un valore, in una tabella larga. Una combinazione distinta delle chiavi di riga identifica una riga di uscita. Una combinazione distinta delle chiavi di colonna identifica una categoria, con tre colonne generate: valore tipizzato, indicatore di esistenza della cella e ordinale della riga sorgente.

Non si tratta di Curve Bundle: non si richiedono curve X/Y, interpolazioni o coordinate ordinate. L'operazione non esegue aggregazioni. Se più righe hanno la stessa coppia di tuple chiave, la richiesta è rifiutata. Per risolvere duplicati occorre scegliere preventivamente un'operazione separata e una politica scientificamente appropriata.

### 39.1 Configurazione e contratto

| Controllo | Significato |
|---|---|
| Pivot row key Variable IDs | Uno o più ID di variabili chiave di riga, separati da punto e virgola |
| Pivot column key Variable IDs | Uno o più ID di variabili che identificano le categorie di colonna |
| Pivot value Variable ID | Una variabile valore, distinta dalle chiavi |
| Pivot absent cell policy | error: rifiuta combinazioni assenti; masked: conserva celle assenti con maschera |
| Pivot generated Variable ID prefix | Prefisso degli ID generati, per esempio pv_ |

Le chiavi riusano il confronto tipizzato esatto del CORE. Le chiavi mancanti (NaN, cella numerica vuota o stringa vuota) sono rifiutate. Gli infiniti sono distinti secondo il segno; +0 e -0 sono equivalenti per il confronto delle chiavi. Gli interi a 64 bit non sono convertiti in double. Le stringhe sono confrontate letteralmente, senza utilizzare delimitatori per identificare la tupla. Righe e categorie sono ordinate per prima apparizione nella sorgente, non per valore numerico o alfabetico.

Con prefisso pv_, la prima categoria ha gli ID pv_000, pv_000_exists e pv_000_source_row; la seconda ha pv_001, pv_001_exists e pv_001_source_row, e così via. Il valore conserva dtype, unità e rappresentazione della variabile sorgente. Il flag è bool; l'ordinale è int64, unità 1, base zero, -1 se la cella non esiste. L'indice della categoria non sostituisce la chiave: la mappatura completa delle tuple, degli ID e dei tipi è registrata nella ricetta effettiva del Dataset.

| Caso | Valore | exists | source_row |
|---|---|---|---|
| Riga sorgente presente | Valore originale, anche NaN, zero o testo vuoto | true | ordinale originale |
| Riga sorgente assente, float | NaN | false | -1 |
| Riga sorgente assente, intero/bool | 0 | false | -1 |
| Riga sorgente assente, testo | Stringa vuota | false | -1 |

Il flag indica esistenza, non finitezza o validità scientifica. Non trattare gli zeri o le stringhe vuote mascherati come misure. Le colonne delle chiavi sono rappresentative della prima occorrenza. I dati non selezionati non vengono riportati nel nuovo Dataset.

### 39.2 Tabella completa con interi esatti

Le due fixture HDF5 test.pivot.dense.hdf5 e test.pivot.sparse.hdf5 sono state preparate tramite Script Job nativo con DATASET_PUBLICATION_API_v2, esclusivamente per creare i dati. Le trasformazioni sono state eseguite dalla GUI. A=9007199254740993, B=9007199254740994, M=18446744073709551615. La fixture sparse aggiunge la quinta riga alla fixture dense.

| Ordinale | sample_000 | phase | channel | lane | exact_id | reading (V) | note |
|---:|---|---|---|---:|---|---:|---|
| 0 | B | P | z | 2 | 0 | NaN | vuota |
| 1 | A | P | a\|b | 1 | M | -0.0 | literal\|text |
| 2 | A | P | z | 2 | A | +Inf | space here |
| 3 | B | P | a\|b | 1 | B | 3.5 | z |
| 4 (sparse) | A | Q | z | 2 | 7 | 0.0 | last |

![Tavola 148 — Pivot di una tabella completa](immagini/148_pivot_dense.jpg)

*Tavola 148 (storica).* (1) sample_000;phase; (2) channel;lane; (3) exact_id; (4) error; (5) pv_; (6) destinazione; (7–8) namespace module/analysis.python_script e sorgente test.pivot.dense.hdf5.

In Analysis → Dataset Transform scegliere Operation = pivot_long_wide. Configurare la sorgente e i campi della tavola. Destinazione chua.pivot.gui20_13.dense. Eseguire Run → Run enabled analyses. Risultato: 2 righe e 8 colonne, due chiavi di riga e due categorie con tre colonne ciascuna. La categoria pv_000 corrisponde a (z, 2), pv_001 a (a|b, 1). La mappatura è deterministica secondo la prima apparizione, non secondo l'ordinamento dei nomi.

| sample_000 | phase | pv_000 | pv_000_exists | pv_000_source_row | pv_001 | pv_001_exists | pv_001_source_row |
|---|---|---|---:|---:|---|---:|---:|
| B | P | 0 | 1 | 0 | B | 1 | 3 |
| A | P | A | 1 | 2 | M | 1 | 1 |

La lettura indipendente del Dataset ha verificato tutti i valori, compreso M, senza perdita di precisione. I flag sono tutti veri; il valore zero della prima riga è reale, non un segnaposto.

### 39.3 Tabella incompleta: valori floating-point

![Tavola 149 — Pivot con assenti mascherati, float64](immagini/149_pivot_sparse_float.jpg)

*Tavola 149 (storica).* (3) reading; (4) masked; (6) chua.pivot.gui20_13.sparsefloat; (8) test.pivot.sparse.hdf5. Le chiavi e il prefisso restano invariati.

Il risultato è una tabella 3×8, con cinque celle presenti e una assente. Le due categorie mantengono lo stesso significato della tavola 148.

| sample_000 | phase | pv_000 (V) | exists | source_row | pv_001 (V) | exists | source_row |
|---|---|---:|---:|---:|---:|---:|---:|
| B | P | NaN | 1 | 0 | 3.5 | 1 | 3 |
| A | P | +Inf | 1 | 2 | -0.0 | 1 | 1 |
| A | Q | 0.0 | 1 | 4 | NaN | 0 | -1 |

Il primo NaN è una misura non finita già presente; il secondo NaN è il segnaposto della combinazione assente. I flag li distinguono. Il segno di -0.0 è preservato nella cella valore. Entrambe le variabili valore conservano l'unità V.

### 39.4 Tabella incompleta: uint64

![Tavola 150 — Pivot con assenti mascherati, uint64](immagini/150_pivot_sparse_uint64.jpg)

*Tavola 150 (storica).* (3) exact_id; (4) masked; (6) chua.pivot.gui20_13.sparseuint.

La quinta osservazione introduce la riga (A,Q): pv_000=7, exists=true, ordinale 4; pv_001=0, exists=false, ordinale -1. Il dtype rimane uint64 e il valore massimo è conservato nella riga (A,P). Il valore reale zero della riga (B,P) non viene confuso con il segnaposto.

### 39.5 Tabella incompleta: testo

![Tavola 151 — Pivot con assenti mascherati, string](immagini/151_pivot_sparse_text.jpg)

*Tavola 151 (storica).* (3) note; (4) masked; (6) chua.pivot.gui20_13.sparsetext.

La cella pv_000 della riga (B,P) contiene una stringa vuota presente nella sorgente. La cella pv_001 della riga (A,Q) contiene il segnaposto vuoto. Le due condizioni sono separate da exists e source_row. Le stringhe literal|text e space here sono conservate, senza interpretare il carattere | come separatore di chiave.

### 39.6 Rifiuti, provenienza e limiti

Il caso incompleto in modalità error viene rifiutato; una seconda prova con la fixture di Duplicate Rows rifiuta una coppia di chiavi ripetuta anche con masked. Il controllo dei ruoli, della lista delle chiavi, delle collisioni dei nuovi ID e dei mancanti è del CORE. Nessun Dataset parziale è pubblicato nei due rifiuti GUI.

La ricetta effettiva contiene pivot_column_map, pivot_input_variables, le cardinalità e le politiche di confronto, ordine, assenza e duplicazione. Una futura operazione inversa può usare le maschere, gli ordinali e la mappa per ricostruire la proiezione delle variabili scelte; non è promessa una ricostruzione delle colonne escluse o di rappresentazioni di chiave equivalenti (ad esempio +0 e -0). La verifica round-trip mediante Pivot Wide to Long è prevista nello step 20.14. Non si eredita un risultato statistico attivo della tabella originaria, né si certifica una nuova sequenza di rapporti logaritmici invertibili.

Prima versione: una variabile valore, massimo 1.000.000 righe sorgente, 128 categorie di colonna, 2.000.000 celle valore (ciascuna con flag e ordinale). Sono limiti prudenziali, non derivati da benchmark. Quattro pubblicazioni GUI controllate integralmente, due rifiuti GUI, tredici rifiuti mirati dell'API e regressione Grouped Aggregation byte-identica. Le quattro sorgenti sono immutate. Il collaudo ha usato fixture piccole in ingresso HDF5 e uscita CSV automatica; non costituisce una verifica di tutti i tipi, di grandi Dataset, output HDF5, dimensioni limite, metadati scientifici ereditati o inverse round-trip. Nessuna regressione globale.


## 40. Pivot Wide to Long


**Configurazione nell’interfaccia 0.38.0 — restore_pivot.**

![Tavola 220 — Pivot Wide to Long — restore_pivot, interfaccia attuale](immagini/220_current_pivot_wide_long.jpg)

*Tavola 220.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.pivot.gui20_13.dense. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


**Configurazione nell’interfaccia 0.38.0 — explicit_columns.**

![Tavola 221 — Pivot Wide to Long — explicit_columns, interfaccia attuale](immagini/221_current_pivot_wide_long_explicit.jpg)

*Tavola 221.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.pivot.gui20_13.dense. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.33.0 con MP029. La GUI pivot_wide_long realizza la trasformazione tabellare inversa: una riga di una tabella larga può produrre più righe di una nuova tabella lunga. Non è limitata a curve X/Y. Il CORE esegue tutto il riordinamento e la pubblicazione atomica del Dataset; il modulo configura soltanto la ricetta.

### 40.1 Modalità e campi

| Campo | Significato |
|---|---|
| Wide to Long mode | explicit_columns: colonne dichiarate; restore_pivot: ricetta CORE di un pivot diretto |
| Wide to Long row key IDs | Chiavi di riga da conservare, separate da punto e virgola, soltanto nella modalità esplicita |
| Wide value Variable IDs | ID delle colonne da trasformare in righe, nell'ordine indicato, soltanto in modalità esplicita |
| Output category Variable ID | Nuovo ID della colonna testuale che contiene gli ID originali delle colonne larghe |
| Output value Variable ID | Nuovo ID della colonna valore tipizzata |
| Wide to Long lineage prefix | Prefisso dei campi di provenienza, per esempio unpivot_ |

In explicit_columns le colonne valore devono avere identici dtype, unità e rappresentazione fisica (anche metadati di calibrazione e riferimento temporale). Le incompatibilità vengono rifiutate: normalizzare preventivamente i dati in modo esplicito, non imporre un'unità comune senza conversione. Le righe vengono emesse nell'ordine della sorgente larga; all'interno di ogni riga, nell'ordine della lista di colonne. Tutte le celle selezionate sono conservate, anche NaN, Inf e stringhe vuote. Questa modalità non cerca automaticamente maschere di presenza e non deduce che chiavi ripetute identifichino la stessa riga.

Entrambe le modalità producono unpivot_wide_row (uint64, unità 1, ordinale a base zero della riga larga) e unpivot_wide_variable_id (string, ID della variabile larga). restore_pivot produce anche unpivot_original_row (uint64, unità 1, ordinale a base zero della sorgente lunga originaria).

### 40.2 Conversione esplicita delle colonne

![Tavola 152 — Wide to Long con colonne esplicite](immagini/152_unpivot_explicit.jpg)

*Tavola 152 (storica).* (1) explicit_columns; (2) sample_000;phase; (3) pv_001;pv_000; (4) category; (5) value; (6) unpivot_; (7) destinazione; (8–9) namespace e sorgente.

In Analysis → Dataset Transform selezionare Operation = pivot_wide_long. Utilizzare chua.pivot.gui20_13.dense, namespace module/analysis.dataset_transform, creato nella sezione 39.2. Destinazione chua.unpivot.gui20_14.explicit. Eseguire Run → Run enabled analyses. Si ottiene una tabella 4×6. Con A=9007199254740993, B=9007199254740994 e M=18446744073709551615:

| sample_000 | phase | category | value (uint64) | unpivot_wide_row | unpivot_wide_variable_id |
|---|---|---|---|---:|---|
| B | P | pv_001 | B | 0 | pv_001 |
| B | P | pv_000 | 0 | 0 | pv_000 |
| A | P | pv_001 | M | 1 | pv_001 |
| A | P | pv_000 | A | 1 | pv_000 |

La scelta pv_001;pv_000 inverte deliberatamente l'ordine naturale delle colonne. Il massimo uint64 rimane esatto. Category contiene gli ID delle variabili, non le etichette visualizzate e non la categoria originale della ricetta Long to Wide.

### 40.3 Ripristinare una tabella lunga da un pivot diretto

![Tavola 153 — Ripristino della tabella completa](immagini/153_unpivot_restore_dense.jpg)

*Tavola 153 (storica).* (1) restore_pivot; (2–5) campi non applicabili; (6) unpivot_; (7) chua.unpivot.gui20_14.dense; (8–9) namespace e sorgente chua.pivot.gui20_13.dense.

Il CORE legge la ricetta dalla sorgente canonica, verifica la corrispondenza dei descrittori e delle variabili, le maschere e gli ordinali e ripristina gli ID di riga, categoria e valore originali. I campi di configurazione espliciti non vengono utilizzati. Non si può applicare restore_pivot a una tabella larga arbitraria senza la ricetta diretta.

Il risultato è 4×8: sample_000, phase, channel, lane, exact_id e le tre colonne di lineage. Il confronto con la fixture lunga originale conferma ordine e valori tipizzati delle cinque colonne scelte:

| sample_000 | phase | channel | lane | exact_id | unpivot_original_row |
|---|---|---|---:|---|---:|
| B | P | z | 2 | 0 | 0 |
| A | P | a\|b | 1 | M | 1 |
| A | P | z | 2 | A | 2 |
| B | P | a\|b | 1 | B | 3 |

Le colonne unpivot_wide_row e unpivot_wide_variable_id, non mostrate qui, identificano la cella della tabella larga da cui proviene ciascuna osservazione. L'ordine recuperato è quello della tabella lunga, non quello per righe e colonne della tabella larga.

### 40.4 Ripristino di un pivot incompleto

![Tavola 154 — Ripristino di misure float64 con assenti](immagini/154_unpivot_restore_float.jpg)

*Tavola 154 (storica).* (1) restore_pivot; (7) chua.unpivot.gui20_14.sparsefloat; (9) chua.pivot.gui20_13.sparsefloat.

Le sei celle potenziali del pivot 3×2 corrispondono a cinque osservazioni presenti e una assente. Si recuperano soltanto le cinque righe originarie; non si perde il NaN realmente presente alla riga 0. La colonna reading resta float64 in V; NaN, -0.0, +Inf, 3.5 e +0.0 tornano nell'ordine originale. Il segno degli zeri è controllato mediante confronto della rappresentazione numerica nel verificatore indipendente.

![Tavola 155 — Ripristino di interi uint64 con assenti](immagini/155_unpivot_restore_uint64.jpg)

*Tavola 155 (storica).* (1) restore_pivot; (7) chua.unpivot.gui20_14.sparseuint; (9) chua.pivot.gui20_13.sparseuint.

L'ordinale 0 contiene un valore reale zero e viene ripristinato. La cella assente, pur avendo segnaposto zero, è esclusa perché la maschera era falsa e l'ordinale -1. Il massimo uint64, gli interi oltre 2^53 e il valore 7 dell'ultima osservazione sono conservati.

![Tavola 156 — Ripristino di valori testuali](immagini/156_unpivot_restore_text.jpg)

*Tavola 156 (storica).* (1) restore_pivot; (7) chua.unpivot.gui20_14.sparsetext; (9) chua.pivot.gui20_13.sparsetext.

La stringa vuota realmente osservata resta alla riga 0; la stringa vuota usata come segnaposto della cella assente è esclusa. Le stringhe literal|text e space here, così come le chiavi a|b, sono conservate esattamente.

### 40.5 Rifiuti e limiti

Una prova GUI ha rifiutato la fusione di signal (float64, V) e signal32 (float32, mA) senza una normalizzazione esplicita. Un'altra richiesta di restore_pivot su un Dataset privo della ricetta diretta è stata rifiutata. I controlli mirati dell'API includono anche colonne con dtype identico ma unità differenti, collisioni, ruoli duplicati e opzioni incompatibili. Non sono state pubblicate tabelle parziali.

Il round-trip riguarda la proiezione delle colonne selezionate, i tipi, le unità, i valori e l'ordine originale: non la ricostruzione dell'intero Dataset lungo byte per byte. Le colonne non selezionate nel pivot non sono recuperabili e i rappresentanti equivalenti delle chiavi (per esempio +0 e -0) non possono essere distinti retroattivamente. Non si ricostruiscono automaticamente relazioni fra coordinate, covarianze o risultati statistici attivi. La provenienza conserva l'identità della sorgente larga immediata, la mappa e, per restore_pivot, il riferimento alla sorgente lunga originaria.

Limiti prudenziali: 1.000.000 righe larghe, 128 colonne valore/categorie, 2.000.000 celle logiche. I cinque output GUI, quattro round-trip, due rifiuti GUI, quattordici rifiuti in preflight e regressione Pivot Long to Wide byte-identica costituiscono il perimetro di accettazione. Le sorgenti controllate sono rimaste immutate. Non sono ancora collaudati sistematicamente dataset grandi, output HDF5, ogni combinazione di dtype, metadati temporali/calibrazioni particolari, receipt alterate e limiti dimensionali. Nessun benchmark o regressione globale.


## 41. Split by Intervals


**Configurazione nell’interfaccia 0.38.0 — temporal_set.**

![Tavola 222 — Split by Intervals — temporal_set, interfaccia attuale](immagini/222_current_split_intervals.jpg)

*Tavola 222.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: test.align.time.right. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


**Configurazione nell’interfaccia 0.38.0 — coordinate.**

![Tavola 223 — Split by Intervals — coordinate, interfaccia attuale](immagini/223_current_split_intervals_coordinate.jpg)

*Tavola 223.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: chua.align.gui20_06.time_tie. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.34.0 con MP030. La GUI split_intervals produce più Dataset tabellari da una sola sorgente, mediante un'unica ricetta e transazione CORE. Riusa la pubblicazione atomica di Split Family, i predicati tabellari già esistenti e la risoluzione di segmenti/finestre della Temporal Set API. Il modulo non calcola localmente le selezioni e non pubblica i risultati uno per volta.

### 41.1 Impostazioni

| Campo | Significato |
|---|---|
| Split by Intervals mode | coordinate: intervalli numerici; temporal_set: risorsa temporale esistente |
| Interval axis Variable ID | ID della variabile numerica da confrontare, in coordinate |
| Intervals start,end separated by semicolons | coppie start,end; più intervalli separati da punto e virgola, es. 0,2;2,4 |
| Existing Temporal Set ID | ID della risorsa esistente (segment_set o window_set); non usato in coordinate |
| Boundary policy | half_open: [start,end); last_closed: include l'estremo superiore solo dell'ultimo intervallo dichiarato, che deve avere l'end maggiore |
| Overlap policy | reject: rifiuta sovrapposizioni; allow: assegna una riga a tutti gli intervalli applicabili |
| Nonfinite axis policy | error: rifiuta coordinate non finite; omit: esclude esplicitamente tali righe |
| Output Dataset ID prefix | Prefisso dei nuovi ID Dataset, seguito da 001, 002, ecc. |
| Original source row ordinal Variable ID | Nuovo ID per l'ordinale uint64 a base zero, unità 1 |

Il campo New Dataset ID usato dalle operazioni a risultato singolo non si applica. Nessun risultato può sovrascrivere una sorgente o un Dataset già esistente. Tutti gli intervalli devono produrre almeno una riga: se un solo intervallo è vuoto l'intera richiesta è rifiutata. I limiti sono nella rappresentazione numerica canonica dell'asse, senza conversione di unità o applicazione implicita di calibrazioni. Per gli interi usare limiti decimali interi esatti, anche oltre 2^53; per i floating-point la rappresentazione dei limiti è binary64. Gli intervalli sono valutati sui valori, anche se la coordinata non è ordinata. In ogni risultato resta l'ordine originale delle righe, con tutte le variabili tabellari abilitate e la nuova colonna ordinale.

### 41.2 Intervalli adiacenti

![Tavola 157 — Intervalli adiacenti semiaperti](immagini/157_intervals_adjacent.jpg)

*Tavola 157 (storica).* (1) coordinate; (2) time_s; (3) 0,2;2,4; (5) half_open; (6) reject; (7) error; (8) prefisso chua.intervals.gui20_15.adj_; (9) interval_source_row; (10–11) namespace e sorgente.

In Analysis → Dataset Transform scegliere Operation = split_intervals. Usare chua.align.gui20_06.time_tie nel namespace module/analysis.dataset_transform. L'asse contiene 3, 0, 1, 2, 4 s nell'ordine originale. Eseguire Run → Run enabled analyses. Si ottengono due Dataset, adj_001 con ordinali 1,2 e adj_002 con ordinali 0,3 (tempo 3,2 s, in ordine sorgente). Il campione a 2 s appartiene al secondo intervallo; quello a 4 s è escluso da entrambi. Nel report effettivo si registra una riga non assegnata.

![Tavola 158 — Inclusione dell'ultimo estremo](immagini/158_intervals_last_closed.jpg)

*Tavola 158 (storica).* (5) last_closed; (8) chua.intervals.gui20_15.closed_; altri campi invariati.

Con last_closed i due intervalli sono [0,2) e [2,4]. Le righe di uscita sono rispettivamente 1,2 e 0,3,4. L'ultimo campione è incluso senza duplicare il confine a 2 s. Questa opzione non rende chiusi tutti gli intervalli.

### 41.3 Sovrapposizione esplicita

![Tavola 159 — Intervalli sovrapposti](immagini/159_intervals_overlap.jpg)

*Tavola 159 (storica).* (3) 0,3;2,5; (5) half_open; (6) allow; (8) chua.intervals.gui20_15.overlap_.

| Parte | Intervallo (s) | Ordinali originali |
|---|---|---|
| overlap_001 | [0,3) | 1, 2, 3 |
| overlap_002 | [2,5) | 0, 3, 4 |

La riga 3, tempo 2 s, appartiene a entrambe le parti; cinque righe sorgente producono sei assegnazioni. L'ordinale originale resta uguale nei due risultati: non sono due osservazioni statisticamente indipendenti. Con reject la medesima coppia di intervalli è rifiutata.

### 41.4 Interi a 64 bit

![Tavola 160 — Suddivisione mediante limiti interi esatti](immagini/160_intervals_uint64.jpg)

*Tavola 160 (storica).* (2) unsigned_id; (3) 0,9007199254740993;9007199254740993,18446744073709551616; (8) chua.intervals.gui20_15.uint_; (10–11) module/analysis.python_script, test.identifiers.extreme.hdf5.

Il limite superiore 18446744073709551616 (2^64) è usato esclusivamente come limite di confronto, non come valore di una variabile uint64. Il primo intervallo conserva la riga 0; il secondo conserva le righe 1,2,3 con tutti gli interi originali, compreso UINT64_MAX. Le due colonne originali signed_id e unsigned_id restano tipizzate, senza conversione a double.

### 41.5 Coordinate non finite

![Tavola 161 — Omissione esplicita di NaN e infiniti sull'asse](immagini/161_intervals_nonfinite.jpg)

*Tavola 161 (storica).* (2) signal; (3) -1,1;1,4; (7) omit; (8) chua.intervals.gui20_15.omit_; (11) test.missing.nonfinite.hdf5.

I tre valori non finiti dell'asse signal sono esclusi. Le righe 3 e 5 (zeri con segno) appartengono alla prima parte; la riga 4 (3,5 V) alla seconda. Le altre colonne non sono filtrate né riscritte: il criterio riguarda soltanto l'asse dichiarato. Il report registra tre righe non finite e tre non assegnate. Con error l'intera richiesta è rifiutata.

### 41.6 Finestre temporali native

Per usare temporal_set, definire prima una risorsa Temporal Set del Dataset mediante gli strumenti dedicati di GX-TXT. L'operazione non inventa un generatore parallelo. Il CORE usa la risoluzione nativa dei segmenti o delle finestre (per campioni o durata, eventuale selezione genitore, politica delle finestre parziali), catturata al momento della pianificazione. La sorgente deve coincidere con quella della risorsa; eventuali successive modifiche alla risorsa non riscrivono i Dataset già prodotti. Nel collaudo sono state preparate due risorse di prova mediante la Temporal Set API esistente, soltanto per predisporre le fixture. Le pubblicazioni dei Dataset sono state eseguite dalla GUI.

![Tavola 162 — Finestra parziale inclusa](immagini/162_temporal_partial_include.jpg)

*Tavola 162 (storica).* (1) temporal_set; (4) tset_01501; (6) reject; (8) chua.intervals.gui20_15.include_; (10–11) module/acq.generic_csv e test.align.time.right. I campi di coordinate non si applicano.

La sorgente contiene tre campioni ai tempi 0, 2000, 4000 ms. La risorsa è un window_set, generator_basis=samples, window_size=2, step=2, partial_policy=include. La risoluzione nativa produce win_000001 con row_start=0, row_count=2, e win_000002 con row_start=2, row_count=1. I due Dataset contengono rispettivamente gli ordinali 0,1 e 2.

![Tavola 163 — Finestra parziale esclusa](immagini/163_temporal_partial_drop.jpg)

*Tavola 163 (storica).* (4) tset_01502; (8) chua.intervals.gui20_15.drop_; sorgente invariata.

La seconda risorsa ha gli stessi parametri con partial_policy=drop. Si ottiene un solo Dataset con ordinali 0,1; l'ultima riga resta non assegnata. I conteggi seguono la risoluzione nativa, non un calcolo del modulo. Gli overlap in temporal_set sono valutati sui range di righe risolti.

### 41.7 Atomicità e perimetro del collaudo

Ogni Dataset contiene l'ID del membro nel report effettivo, i limiti o range risolti, la mappa completa dei risultati, i conteggi di righe non assegnate, sovrapposte e non finite e le assegnazioni complessive. La sorgente viene mantenuta. Un test separato, in un processo di verifica dedicato e senza modificare il framework installato, ha materializzato realmente la prima parte, iniettato un errore prima della seconda e verificato l'annullamento dell'intero insieme (payload, metadata e catalogo). Non è un test di crash o interruzione elettrica.

Sette richieste positive mediante GUI, tredici Dataset pubblicati, due richieste GUI rifiutate (parte vuota e overlap non consentito), quattordici rifiuti API e regressione Pivot Wide to Long byte-identica. Schema, valori, unità, ordine, ordinali, conteggi, mappa e sorgenti verificati. La selezione per Temporal Set usa un ID testuale nella configurazione, per non introdurre un requisito erroneamente attivo in altre operazioni della GUI generica. La revisione contestuale dei campi rimane prevista allo step 21.

Limiti prudenziali: 1.000.000 righe sorgente, 128 parti, 20.000.000 confronti riga/intervallo; tutti i risultati non vuoti. Casi piccoli CSV/HDF5 in ingresso, output CSV automatici. Non ancora verificati sistematicamente grandi Dataset, output HDF5, ogni dtype, durata su asse uniforme, segment_set e parent Selection (riuso del resolver nativo), concorrenza o crash. Nessun benchmark o regressione globale; esecuzione multipla atomica non responsive, come Split Family.


## 42. Transpose Matrix/Table


**Configurazione nell’interfaccia 0.38.0 — label_ids.**

![Tavola 224 — Transpose Matrix / Table — label_ids, interfaccia attuale](immagini/224_current_transpose_table.jpg)

*Tavola 224.* (1) Category; (2) Operation; (3) Preview result…, dopo i parametri e la destinazione. Configurazione ripresa dal collaudo già eseguito. Sorgenti nel riquadro 1. Source datasets: primary: test.transpose.matrix.hdf5. Gli ID di uscita illustrati sono quelli del collaudo: se già presenti, scegliere nuovi ID prima di Preview o Run. Nessuna nuova esecuzione è stata effettuata per questa acquisizione.


Disponibile dalla versione 0.35.0 con MP031. La GUI transpose_table utilizza una matrice numerica rettangolare costituita da colonne canoniche esplicitamente selezionate. La trasposizione matematica è eseguita da NUMERIC_API_v1, foundation / tensor / transpose. Dataset Transform si occupa del controllo di compatibilità, delle etichette, della mappatura delle celle e della pubblicazione canonica, senza duplicare l'algoritmo numerico.

### 42.1 Impostazioni e risultato

| Campo | Significato |
|---|---|
| Transpose value Variable IDs | Elenco ordinato degli ID delle colonne numeriche da trasporre, separati da punto e virgola |
| Optional source row label Variable ID | Colonna testuale opzionale contenente le etichette delle righe |
| Transpose output column ID policy | ordinal: ID generati dall'ordinale; label_ids: ID presi esattamente dalle etichette di riga |
| Transpose column prefix | Prefisso degli ID generati (solo ordinal), ad esempio tr_ |
| Output original Variable ID column | ID della nuova colonna contenente gli ID originali delle variabili numeriche |
| New Dataset ID | Identificativo del nuovo Dataset, diverso dalla sorgente |

Se si scelgono M righe e N colonne numeriche (tutte le righe della sorgente, N colonne dichiarate), la matrice risultante ha N righe e M colonne numeriche. Vengono aggiunte due colonne testuali: l'ID delle variabili originali e la relativa etichetta visualizzata (ID indicato nel campo Output original Variable ID column seguito da _label). Le righe di uscita seguono l'ordine della lista di variabili numeriche; le colonne numeriche di uscita seguono l'ordine delle righe sorgente. In modalità ordinal gli ID sono prefisso000, prefisso001 e così via, mentre le etichette testuali sono conservate nel mapping e usate come etichette visualizzate delle colonne. In modalità label_ids ogni etichetta deve essere un ID di variabile valido, non vuoto, univoco e già esatto (senza aggiungere o eliminare spazi).

Le colonne numeriche devono avere dtype, unità e rappresentazione fisica identici; l'unità deve essere dichiarata (1 per grandezze adimensionali). La trasposizione non esegue conversioni, calibrazioni, interpolazioni o sostituzioni. Occorrono valori reali finiti. Il trasporto Numeric usa binary64: ciascun intero deve essere esattamente rappresentabile in questo formato, altrimenti l'intera richiesta è rifiutata. I tipi numerici originali e le unità vengono mantenuti nella pubblicazione. Non si trasformano implicitamente coordinate temporali assolute, rappresentazioni calibrate o covarianze.

### 42.2 Matrice non quadrata, etichette testuali

Il Dataset di prova test.transpose.matrix.hdf5 è stato preparato con uno Script Job nativo esclusivamente per creare i dati. Namespace module/analysis.python_script. Contiene tre righe, due variabili alpha e beta in V (float64), una colonna row_name con r0, r1, r2 e una colonna note con cold start, warm | stage, cold start. Le altre colonne della fixture servono ai controlli di compatibilità.

| row_name | alpha (V) | beta (V) |
|---|---:|---:|
| r0 | 1,25 | -4,5 |
| r1 | -0,0 | 6,25 |
| r2 | 3,75 | 1e-300 |

![Tavola 164 — Trasposizione mediante ordinali](immagini/164_transpose_ordinal.jpg)

*Tavola 164 (storica).* (1) beta;alpha; (2) note; (3) ordinal; (4) tr_; (5) source_variable_id; (6) chua.transpose.gui20_16.ordinal; (7–8) namespace e sorgente.

In Analysis → Dataset Transform scegliere Operation = transpose_table. Configurare i campi della tavola. Eseguire Run → Run enabled analyses. Il risultato è 2×5 (matrice 2×3 e due colonne di identificazione).

| source_variable_id | source_variable_id_label | tr_000 (V) | tr_001 (V) | tr_002 (V) |
|---|---|---:|---:|---:|
| beta | Beta voltage | -4,5 | 6,25 | 1e-300 |
| alpha | Alpha voltage | 1,25 | -0,0 | 3,75 |

Le due colonne tr_000 e tr_002 hanno entrambe etichetta cold start, ma ID distinti. Non si presume che un'etichetta descrittiva identifichi univocamente una riga. L'ordine beta;alpha è rispettato, anziché utilizzare l'ordine originario delle colonne. Il segno di -0,0 e 1e-300 vengono verificati mediante confronto dei valori binari64.

### 42.3 Usare etichette che sono già identificativi

![Tavola 165 — ID di colonna derivati dalle etichette](immagini/165_transpose_label_ids.jpg)

*Tavola 165 (storica).* (1) alpha;beta; (2) row_name; (3) label_ids; (4) non applicabile; (5) source_variable_id; (6) chua.transpose.gui20_16.labels.

Con row_name e label_ids si ottiene direttamente:

| source_variable_id | source_variable_id_label | r0 (V) | r1 (V) | r2 (V) |
|---|---|---:|---:|---:|
| alpha | Alpha voltage | 1,25 | -0,0 | 3,75 |
| beta | Beta voltage | -4,5 | 6,25 | 1e-300 |

I nuovi ID sono le etichette r0, r1 e r2, senza sanitizzazione o rinomina silenziosa. Una stringa contenente spazi non è un valido ID per questa modalità: usare ordinal per etichette descrittive arbitrarie. Anche le collisioni degli ID sono rifiutate.

### 42.4 Doppia trasposizione

![Tavola 166 — Seconda trasposizione](immagini/166_transpose_roundtrip.jpg)

*Tavola 166 (storica).* (1) r0;r1;r2; (2) source_variable_id; (3) label_ids; (5) row_name; (6) chua.transpose.gui20_16.roundtrip; (7–8) module/analysis.dataset_transform, chua.transpose.gui20_16.labels.

La sorgente è ora la tabella ottenuta nella sezione 42.3. Usando come etichette gli ID originali alpha e beta contenuti in source_variable_id, il secondo risultato contiene le colonne numeriche alpha e beta nell'ordine originario e la colonna row_name con r0, r1 e r2. I tre valori di ciascuna colonna, i dtype e l'unità in V sono stati confrontati con la matrice originale.

La doppia trasposizione riguarda la proiezione scelta della matrice, non il recupero dell'intero Dataset o di ogni metadato. Il secondo risultato contiene anche row_name_label, derivata dalle etichette delle colonne r0, r1, r2; le altre colonne originarie, le etichette scientifiche non più rappresentate come assi e le relazioni di coordinate non vengono ricostruite automaticamente. Il mapping delle due operazioni resta registrato nella provenienza canonica.

### 42.5 Interi esatti

![Tavola 167 — Trasposizione di colonne uint64](immagini/167_transpose_uint64.jpg)

*Tavola 167 (storica).* (1) exact_a;exact_b; (2) row_name; (3) ordinal; (4) tr_; (5) source_variable_id; (6) chua.transpose.gui20_16.integer; (8) test.transpose.matrix.hdf5.

| source_variable_id | tr_000 | tr_001 | tr_002 |
|---|---|---|---|
| exact_a | 0 | 9007199254740992 | 9223372036854775808 |
| exact_b | 9007199254740994 | 4 | 8 |

Le colonne restano uint64, unità 1. I valori oltre 2^53 qui scelti sono esattamente rappresentabili in binary64: anche 2^63 è una potenza di due. Non tutti gli interi oltre 2^53 hanno questa proprietà. Il test GUI su test.identifiers.extreme.hdf5, variabile unsigned_id, è stato rifiutato per perdita potenziale di precisione, senza pubblicare un Dataset. Anche la richiesta di trasporre insieme alpha (V) e gamma (mA) è stata rifiutata. Prima di combinare variabili con unità compatibili ma diverse, effettuare una conversione esplicita e verificare lo schema.

### 42.6 Provenienza e limiti

I due mapping transpose_row_map e transpose_column_map identificano rispettivamente la variabile sorgente per ciascuna riga di uscita e l'ordinale sorgente per ciascuna colonna numerica di uscita. Il report registra le dimensioni, le politiche di ammissione e l'autorità Numeric. Non si inventano normali binding fra colonne quando gli assi della matrice sono stati scambiati. I risultati statistici attivi non sono ereditati come se fossero riferiti alla nuova disposizione delle osservazioni.

Quattro pubblicazioni GUI, due rifiuti GUI, diciassette verifiche negative API; regressione Split by Intervals con entrambi i risultati byte-identici. Valori, ordine, etichette, unità e dtype verificati con un controllo indipendente in sola lettura. Quattro sorgenti immutate. Limiti prudenziali: massimo 256 righe sorgente (numero di colonne numeriche risultanti) e 1024 variabili valore, dati reali finiti. Questo contratto è per tabelle numeriche omogenee di variabili rank-one, non per l'editing di tensori arbitrari rank-n. Non ancora verificati sistematicamente HDF5 in uscita, tutti i dtype/forme degeneri, matrici prossime ai limiti o tutte le rappresentazioni temporali/calibrate. Nessun benchmark o regressione globale. Il secondo blocco del piano (20.01–20.16) è terminato nel perimetro di accettazione documentato; la revisione GUI e il collaudo generale restano agli step 21 e 22.


## 43. Interfaccia contestuale

Dalla versione 0.36.0, l'Analysis form del CORE presenta prima le sorgenti, poi la scelta dell'operazione e i soli parametri applicabili. Non occorre più scorrere tutte le 192 righe di configurazione. Il collaudo ha osservato da 2 a 16 righe di configurazione visibili per le 34 operazioni nelle modalità provate. Le impostazioni non visibili sono conservate, non azzerate. Le risorse non pertinenti non vengono risolte o validate per il Run corrente.

### 43.1. Sorgente, categoria e operazione

![Tavola 168 — configurazione contestuale Project Variables](immagini/168_context_project.jpg)

*Tavola 168 (storica).* (1) Dataset ID nel Namespace della sorgente; (2) categoria; (3) operazione; (4) Choose… per la lista di variabili; (5) New Dataset ID. Selezionare Run / recalculate now e usare Run per eseguire. Scegliere una categoria non avvia il calcolo.

Le categorie dell'interfaccia sono Curve families (4), Rows and selections (12), Columns and reshape (6), Merge and align (3), Coordinates and units (5), Numerical analysis (4). Ogni operazione mostra una breve spiegazione in inglese. I nomi leggibili sono etichette: gli ID salvati nel manifesto restano quelli canonici indicati nei capitoli precedenti.

### 43.2. Selettori delle variabili

![Tavola 169 — selezione ordinata delle variabili](immagini/169_context_variable_picker.jpg)

*Tavola 169 (storica).* La finestra Choose… elenca le variabili canoniche della sorgente con ID, display label, dtype e unità. Nella selezione multipla, scegliere le righe disponibili, trasferirle nella lista ordinata e usare i pulsanti Up/Down per cambiarne la posizione. Apply conferma l'ordine degli ID; Cancel non modifica il campo. È ancora possibile inserire manualmente gli ID. Il selettore a scelta singola e i campi delle tabelle ripetibili rispettano il ruolo sorgente; il selettore destro di Align by Coordinate / Time segue il Dataset destro. La scelta non implica conversioni di unità.

Il collaudo mediante Project Variables ha pubblicato beta;alpha, tre righe, dal Dataset HDF5 test.transpose.matrix.hdf5. Ordine, valori numerici e provenienza sono verificati. Il confronto binario ha rilevato la normalizzazione di -0.0 a +0.0 nella proiezione ordinaria. Il caso 269 è accettato come comportamento della rappresentazione numerica ed è documentato al capitolo 12: non è un difetto numerico. Non si garantisce l'identità bit per bit dello zero con segno.

### 43.3. Parametri condizionali

![Tavola 170 — Baseline Correction: costante esplicita](immagini/170_context_baseline_constant.jpg)

*Tavola 170 (storica).* (1) Baseline method = constant; (2) Constant mode = explicit; (3) Constant value, nell'unità Y. Non sono mostrati i parametri AsLS o del polinomio. Questa è una schermata di configurazione, non un nuovo risultato scientifico.

![Tavola 171 — Baseline Correction: AsLS](immagini/171_context_baseline_asls.jpg)

*Tavola 171 (storica).* (1) Baseline method = asls; (2) Lambda; (3) Asymmetry p; (4) Maximum iterations; (5) Relative weight tolerance; (6) Grid policy. Passando da constant ad asls la precedente costante resta memorizzata. I parametri di uscita sono più in basso nella form; scorrere per raggiungere New Dataset ID. La schermata mostra la configurazione, non una nuova esecuzione AsLS.

Lo stesso principio vale per la tolleranza Wide di Curve Bundle, i campi slice/predicate di Subset Rows, le chiavi di Merge/Join, i modi di Missing Values e Pivot Wide to Long, e per i campi dipendenti degli altri operatori.

### 43.4. Risorse e operazioni strutturali

![Tavola 172 — Split by Intervals: Temporal Set](immagini/172_context_temporal_set.jpg)

*Tavola 172 (storica).* (1) Interval source = temporal_set; (2) Existing Temporal Set, selettore nativo; (3) Overlap policy; (4) Output Dataset ID prefix; (5) Original row ordinal ID. Non occorre scrivere a mano l'ID del Temporal Set. Il campo New Dataset ID singolo non è applicabile e non compare.

![Tavola 173 — Transpose Matrix / Table](immagini/173_context_transpose.jpg)

*Tavola 173 (storica).* (1) Value Variables (ordered); (2) Source row label Variable (optional); (3) Output column IDs; (4) Column ID prefix; (5) New Dataset ID. La selezione delle variabili avviene sulla sorgente effettiva. Per questa schermata non è stato eseguito un ulteriore transpose.

### 43.5. Stato delle verifiche e limiti

Verificati nella GUI Tk effettiva: tutte le 34 scelte, diversi cambi di modalità, conservazione dei valori nascosti, selezione ordinata e Apply, ruoli sorgente dinamici nelle form e nelle righe, Temporal Set, eliminazione delle trace e ricostruzione della form. Una pubblicazione Project Variables dalla nuova GUI è riuscita; confronto numerico e provenienza PASS; differenza di rappresentazione dello zero con segno accettata e documentata (caso 269). I test scientifici completi delle 34 operazioni nella nuova interfaccia restano all'accettazione finale. Nello step 21.01 anteprima e ricetta condivisa non erano ancora esposte; sono state introdotte successivamente nello step 21.02 (capitolo 44). La revisione della navigazione per tutte le operazioni e il collaudo a due risoluzioni sono stati effettuati successivamente nello step 21.03 (capitolo 45). Le schermate di questo capitolo sono acquisizioni reali del collaudo Xvfb 1600×1000, con soli ritagli e numerazione esplicativa.


## 44. Anteprima non distruttiva

Disponibile dalla versione 0.37.0 con MP034. L'anteprima viene avviata esplicitamente dall'interfaccia Analysis; non parte quando si cambia un parametro o si seleziona un Dataset. Non crea un Dataset tecnico, non modifica la sorgente o il report precedente e non prenota l'ID del risultato.

### 44.1 Aprire l'anteprima

![Tavola 174 — Pulsante Preview result](immagini/174_preview_button.jpg)

*Tavola 174 (storica).* (1) Preview result…, sotto i parametri. Configurare prima sorgenti, operazione, variabili, politiche e ID di destinazione. L'anteprima utilizza la configurazione corrente, non quella dell'ultima esecuzione. Non è necessario abilitare Run per vedere il risultato; per pubblicare si utilizza successivamente il normale Run.

La computazione è completa, attraverso i medesimi contratti del CORE; solo la visualizzazione è limitata. Una sola richiesta in primo piano e nessun timer periodico aggiunto. Per questa versione il pulsante Close è disponibile dopo la conclusione del calcolo: non viene ancora promesso un comando Cancel o una percentuale di avanzamento. I limiti scientifici e dimensionali di ciascuna operazione restano invariati.

### 44.2 Dati, schema e ricetta

![Tavola 175 — Anteprima tabellare](immagini/175_preview_data.jpg)

*Tavola 175 (storica).* (1) stato e numero complessivo dei risultati; (2) Dataset di uscita selezionato; (3) dimensioni effettive e contratto; (4) indicazione del campione visualizzato; (5) Close.

Esempio Project Variables: test.transpose.matrix.hdf5, variabili beta;alpha, destinazione chua.preview.gui21_02.project. La tabella mostra tre righe e due colonne con intestazioni beta (V), alpha (V). Il valore zero della seconda riga di alpha segue la normalizzazione ammessa e documentata al capitolo 12. Il risultato non viene pubblicato aprendo o chiudendo la finestra.

![Tavola 176 — Schema tipizzato](immagini/176_preview_schema.jpg)

*Tavola 176 (storica).* (1) Variable schema; (2) numero di variabili mostrate. Lo schema riporta ID, display label, dtype e unità: non bisogna dedurre il tipo dal formato testuale mostrato nella scheda Data sample.

![Tavola 177 — Ricetta](immagini/177_preview_recipe.jpg)

*Tavola 177 (storica).* (1) Recipe. È la ricetta passata all'autorità scientifica, o la ricevuta della preparazione numerica nei due percorsi specializzati. Questa scheda è di sola lettura. Non è un editor di script e non richiede chiamate API manuali.

### 44.3 Valori esatti e più Dataset

![Tavola 178 — Interi a 64 bit](immagini/178_preview_integer.jpg)

*Tavola 178 (storica).* Proiezione unsigned_id;signed_id da test.identifiers.extreme.hdf5. Gli interi sono visualizzati come testo decimale esatto, senza passaggio attraverso il formato numerico JSON in virgola mobile. Sono visibili 18446744073709551615 e -9223372036854775808, con unità 1. Le colonne numeriche sono allineate a destra; la larghezza tiene conto dei valori mostrati.

![Tavola 179 — Anteprima dei risultati multipli](immagini/179_preview_split.jpg)

*Tavola 179 (storica).* (1) due Dataset e quattro assegnazioni totali; (2) selettore Output Dataset; (3) dimensioni della seconda parte; (4) barra di scorrimento orizzontale.

Per Split by Intervals usare chua.align.gui20_06.time_tie, time_s, intervalli 0,2;2,4, half_open, reject, error. Prefisso chua.preview.gui21_02.split_. La vista mostra le due parti con due righe e otto variabili ciascuna; la seconda parte conserva le coordinate 3 e 2 nell'ordine originario. Nessuna parte è registrata durante l'anteprima. Per Split Family e Split by Intervals il CORE mantiene l'autorità di pubblicazione multipla atomica. L'anteprima non è un'esecuzione parziale della prima parte.

### 44.4 Percorsi numerici distinti

![Tavola 180 — Anteprima di Resample Grid](immagini/180_preview_resample.jpg)

*Tavola 180 (storica).* La griglia uniforme -13,-3, passo 0,3, metodo linear, genera 34 righe da chua.bundle.gui02.wide.tolerance. La vista mostra le prime 20, con unità V e mA. Utilizza l'effettiva preparazione Numeric già usata dal Run; non interpolazioni locali o dati simulati.

![Tavola 181 — Anteprima di Align by Coordinate / Time](immagini/181_preview_alignment.jpg)

*Tavola 181 (storica).* Allineamento temporale nearest di test.align.time.left e test.align.time.right, conferma dello zero condiviso, nessuna estrapolazione. Cinque righe e sette variabili, comprese le colonne di stato e provenienza. Le righe non disponibili sono mantenute con NaN e relativo stato. Le colonne aggiuntive si raggiungono con lo scorrimento orizzontale. La preparazione scientifica e i descrittori sono condivisi con la pubblicazione, senza un secondo algoritmo.

### 44.5 Rifiuti e pubblicazione

![Tavola 182 — Rifiuto di una destinazione già esistente](immagini/182_preview_collision.jpg)

*Tavola 182 (storica).* Richiesta Project Variables con destinazione chua.gui21_01.project già registrata. La finestra segnala il rifiuto e permette di chiuderla, cambiare l'ID e riprovare. Un ID di variabile non valido è analogamente rifiutato. Nessun Dataset parziale è creato. I dettagli tecnici dell'errore sono visibili per il collaudo.

Dopo Close, Run usa la medesima costruzione della ricetta, ma la configurazione e la revisione delle sorgenti sono quelle correnti. Una preview non riserva la destinazione, non mantiene un piano riutilizzabile e non garantisce il risultato se successivamente cambiano i parametri o le sorgenti. I normali controlli del CORE su sorgenti e collisioni rimangono in vigore. Un nuovo Run ripete la preparazione, evitando di pubblicare un piano obsoleto.

### 44.6 Perimetro e limiti

Per le 32 scelte che usano il Manifest di Dataset Transform è presente un unico punto di deviazione verso il piano e la vista logica del CORE, dopo la costruzione della ricetta ordinaria e prima della pubblicazione. Resample Grid e Align by Coordinate / Time usano gli stessi risultati e descrittori preparati per Publication v2, fermandosi prima di aprire il writer.

Il campione visualizza al massimo le prime 20 righe, le prime 24 variabili, uno schema di massimo 512 variabili e i primi 128 risultati; il numero di righe campionate si riduce se si mostrano molte parti. Le dimensioni complessive sono indicate separatamente. Le stringhe lunghe possono essere abbreviate. Questi limiti riguardano il display, non il calcolo o il Dataset che verrebbe pubblicato. Non è un visualizzatore integrale del risultato né un benchmark.

Collaudo mirato in GUI reale: Project Variables, interi estremi, entrambe le parti di Split by Intervals, Resample Grid e Align by Coordinate / Time; due rifiuti, risorse temporanee rilasciate e una successiva pubblicazione Project Variables. Confronti di valori, schema visualizzato, conteggi, sorgenti e catalogo: verificati nel perimetro del report. I file del catalogo, runtime precedente, report precedente e sei sorgenti sono rimasti invariati durante le anteprime. La pubblicazione successiva è stata esplicitamente avviata dalla pagina Run. Non tutte le 34 operazioni sono state rieseguite singolarmente in anteprima in questo sottostep; la verifica complessiva resta all'accettazione 22. La revisione del layout, dei rifiuti e delle configurazioni attuali è documentata al capitolo 45 (step 21.03).


## 45. Interfaccia adattiva e ricerca

Versione 0.38.0, MP035. L'Analysis form usa la configurazione contestuale già descritta al capitolo 43. Gli identificativi delle operazioni e dei campi rimangono invariati; non viene effettuata alcuna trasformazione quando si cambia la disposizione dei controlli. Tutte le indicazioni dell'interfaccia sono in inglese.

### 45.1 Disposizione della form e tabelle

![Tavola 225 — small project](immagini/225_current_small_project.jpg)

*Tavola 225.* Forma a 1024×768. (1) sorgenti; (2) categoria e operazione; (3) Choose…; (4) sezione Output. Scorrere di poco per Preview result….

![Tavola 226 — small table](immagini/226_current_small_table.jpg)

*Tavola 226.* Prova geometrica a 1024×768: (1) Remove, disattivato al numero minimo di righe; (2) campi della riga; (3) filtro esatto; (4) + Add. La schermata usa valori di prova per il layout, non una nuova ricetta scientifica eseguita. La corrispondente forma tabellare di Build Family è illustrata al capitolo 3.


La larghezza disponibile determina la disposizione delle tabelle ripetibili. Nella forma ampia i membri, le coppie di chiavi e le altre righe di configurazione sono affiancati per colonne; nella forma stretta, ogni riga diventa un gruppo di controlli etichettati con i relativi Add e Remove. Il contenuto e l'ordine delle righe rimangono invariati. Le tabelle lunghe si raggiungono mediante lo scorrimento verticale dell'Analysis form. Gli ID lunghi nei campi di testo non vengono abbreviati nel valore salvato: per leggerli o modificarli per intero usare il cursore nel campo oppure la forma stretta. Le unità e i tipi non vengono dedotti dalle etichette.

### 45.2 Ricerca e ordinamento delle variabili

![Tavola 227 — search picker](immagini/227_current_search_picker.jpg)

*Tavola 227.* Selettore delle variabili. (1) Filter e Clear, con conteggio dei risultati; (2) metadati corrispondenti; (3) lista scelta e pulsanti di ordinamento; (4) Use selection. Il filtro uint64 non modifica le due variabili già scelte beta e alpha.


Choose… apre il selettore dei metadati canonici della sorgente corrente. Filter confronta, senza distinzione tra maiuscole e minuscole, il testo con identificativo, display label, tipo e unità. Premere Invio per aggiornare il filtro se necessario. Clear ripristina l'intero elenco disponibile. Le variabili già scelte nella colonna Selected (in order) non vengono eliminate quando il filtro cambia. Add, Remove, Move up e Move down operano sulla selezione, Use selection applica gli ID, Cancel lascia il campo precedente invariato. Usare le scrollbar orizzontali per ID e descrizioni estese. I tooltip sui parametri spiegano le unità, i limiti e le politiche; la scelta scientifica rimane esplicita.

### 45.3 Anteprima e diagnostica

![Tavola 228 — small preview](immagini/228_current_small_preview.jpg)

*Tavola 228.* Anteprima a 1024×768: (1) stato, (2) schede, (3) campione e unità, (4) Close. La finestra contiene tutti i controlli essenziali senza tagli.

![Tavola 229 — error summary](immagini/229_current_error_summary.jpg)

*Tavola 229.* Rifiuto di un ID già esistente. (1) diagnostica principale; (2) istruzione di recupero; (3) Show details; (4) Close. La traccia tecnica è inizialmente nascosta.

![Tavola 230 — dettagli della diagnostica](immagini/230_current_error_details.jpg)

*Tavola 230.* (1) messaggio principale; (2) parte iniziale dei dettagli tecnici. Il ritaglio esclude i percorsi locali di installazione; Hide details richiude la traccia e Close ritorna alla configurazione.


Preview result… non pubblica dati. Se la richiesta è rifiutata, leggere innanzitutto il messaggio principale e verificare la sorgente, le variabili, i parametri e la destinazione. Show details espone i dettagli tecnici originali; Close non modifica il Dataset. Dopo la correzione, ripetere l'anteprima e utilizzare Run solo se si desidera pubblicare.

### 45.4 Verifiche e perimetro documentale

Collaudi della GUI effettiva a 1024×768 e 1600×1000, con restringimento e ripristino della finestra: layout adattivo, assenza di campi di tabella tagliati orizzontalmente nei casi provati, ordine e valori conservati, ricerca per etichetta e tipo, Cancel, tooltip, rifiuto con dettagli espandibili, preview e accessibilità di Close. Catalogo, report precedente e sorgente di prova sono rimasti invariati. Le 34 operazioni hanno tutte una nuova configurazione illustrata nei rispettivi capitoli; sei configurazioni di modalità alternative sono state aggiunte, e Build Family e Join by Key hanno tavole di continuazione. Le 42 tavole operative sono nuove acquisizioni della GUI, non ricostruzioni grafiche. Le tavole storiche sono conservate e contrassegnate: non sono state riacquisite tutte le varianti e tutte le schermate di risultato preesistenti. Le nuove figure riguardano il layout e l'uso dei controlli, non un nuovo collaudo scientifico delle ricette. Altre DPI, sistemi operativi, ogni combinazione di risoluzione e tema, e il collaudo complessivo di Run/Preview rimangono fuori da questa verifica mirata.

Le immagini originali e i report sono disponibili nella cartella di verifica step21_03. Il collaudo positivo complessivo (34/34 operazioni) è documentato nello step 22 e nel rapporto di rilascio; le acquisizioni di questo capitolo restano evidenze storiche di 0.38.0.
