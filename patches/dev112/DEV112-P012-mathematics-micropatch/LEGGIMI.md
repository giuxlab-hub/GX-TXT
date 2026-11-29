# Micropatch locale per Mathematics Explorer su GX-TXT P012

Per **GX-TXT Pipeline v0.9.8.10-dev-112-p012** con **Mathematics Explorer 0.2.0** su **Debian 13 amd64**. Crea una copia separata e prepara il provider delle funzioni reali scalari con le dipendenze della macchina locale. Il pacchetto include l’installatore Python. I pacchetti Python vengono scaricati dagli archivi Debian già configurati in APT. GX-TXT viene copiato dalla propria installazione P012.

## Preparazione

Serve una P012 installata che corrisponda ai manifesti di rilascio, oltre a Python 3.13, `python3-venv`, APT e Tk già disponibili. Nella destinazione serve spazio per una copia del framework. Usa una directory di destinazione nuova e mantieni riservati i percorsi dei tuoi dati.

1. Scompatta l’archivio della micropatch.
2. Dal terminale nella directory estratta, indicane la sorgente P012 e la nuova destinazione. Nell’esempio si usa la directory `gx-txt` come sorgente.

   ```sh
   /usr/bin/python3 -I install.py "$HOME/gx-txt" "$HOME/gx-txt-p012-algebra"
   ```

3. Avvia la copia con:

   ```sh
   "$HOME/gx-txt-p012-algebra/avvia-gxtxt-algebra"
   ```

Il launcher seleziona il Python della copia e usa la propria configurazione. Crea una Sessione per gli esercizi oppure importa una copia della Sessione che vuoi provare. Per tornare alla P012 normale, chiudi questa istanza e riapri la tua installazione originale. Se la copia smette di funzionare dopo un aggiornamento delle librerie Debian, ricrea la copia in una nuova directory. I manifesti contengono i percorsi della destinazione, quindi usa l’installatore nella posizione definitiva.

## Versioni successive

Questa micropatch si applica solo alla P012 già indicata. Quando la correzione ufficiale sarà inclusa e verificata in P013, per gli stessi esercizi si userà la P013 standard. Installa la patch ufficiale partendo dalla tua copia originale di GX-TXT.

## Dettaglio tecnico

I casi di partenza erano il percorso assoluto di una libreria appartenente alla build, il profilo Host ereditato da quella macchina e l’assenza di `jsonschema` nel runtime locale. L’installatore verifica i manifesti P012 e i file del framework, ricava i percorsi e le impronte dei file effettivi e aggiorna i riferimenti tra profilo, provider e catalogo. La libreria nativa viene verificata nella posizione relativa prevista dalla P012. I controlli di identità, integrità e ammissione del provider continuano a operare. La micropatch riguarda il provider scalare usato negli esercizi. Per i provider scientifici specializzati valgono i prerequisiti e i limiti della build P012.

L’installatore è distribuito con licenza GPL-3.0-or-later. I programmi e i pacchetti di provenienza conservano le rispettive licenze.
