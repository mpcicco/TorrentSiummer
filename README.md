# Scova

**Scrivi il titolo di un film o di una serie, premi Invio, e il torrent giusto parte da solo in qBittorrent.**

Scova è una piccola app per Mac che sta nella barra dei menu. Cerca con i plugin di ricerca del tuo qBittorrent, confronta i risultati, scarta quelli scadenti e avvia il download del migliore. Non devi più scorrere elenchi di torrent.

Non servono account, abbonamenti o chiavi, e **non usa l'intelligenza artificiale**: la scelta segue regole fisse, scritte nel codice.

## Cosa serve

- Un Mac con **macOS 14 (Sonoma) o successivo**, Apple Silicon o Intel. Non funziona su Windows e Linux.
- [**qBittorrent**](https://www.qbittorrent.org/download).

Al resto pensa la guida che si apre al primo avvio.

## Installazione

### 1. Installa Scova

Apri l'app **Terminale** (⌘ Spazio, scrivi "Terminale", Invio), incolla questa riga e premi Invio:

```bash
curl -fsSL https://raw.githubusercontent.com/mpcicco/Scova/main/install.sh | bash
```

Scarica l'app, la mette in Applicazioni e la apre. Non chiede password. Se vuoi, prima puoi leggere [cosa fa lo script](install.sh).

<details>
<summary>Preferisci non usare il Terminale?</summary>

1. Scarica [Scova.zip](https://github.com/mpcicco/Scova/releases/latest/download/Scova.zip) e aprilo con un doppio clic.
2. Trascina **Scova** nella cartella Applicazioni e aprila. macOS la blocca, perché l'app non è registrata presso Apple (richiede un abbonamento a pagamento): chiudi l'avviso.
3. Vai in **Impostazioni di Sistema → Privacy e sicurezza**, scorri in basso e premi **Apri comunque** accanto a Scova. Serve solo la prima volta.

</details>

### 2. Segui la guida

Al primo avvio Scova controlla cosa manca e ti dice come rimediare. I passaggi si spuntano da soli man mano che li completi.

<img src="docs/configurazione.png" width="560" alt="La finestra di configurazione, con i passaggi completati e quelli da fare">

| Passaggio | Cosa fare se manca |
|---|---|
| **qBittorrent** | Scaricalo, trascinalo in Applicazioni e aprilo una volta. |
| **Python** | Premi *Installa Python* e conferma nella finestra di macOS. Sono gli strumenti gratuiti di Apple: il download può essere lungo. |
| **Motore di ricerca** | In qBittorrent: menu *Visualizza → Motore di ricerca* (in inglese *View → Search Engine*). |
| **Plugin di ricerca** | In qBittorrent, scheda *Ricerca*: *Estensioni ricerca…* in basso a destra, poi *Verifica aggiornamenti* (in inglese *Search plugins… → Check for updates*). Installa i plugin ufficiali. |

Alla fine premi **Prova le fonti** per controllare che la ricerca risponda, poi **Inizia a usare Scova**.

## Come si usa

1. Premi **⌃⌥⌘ S** (Control + Opzione + Comando + S) da qualsiasi app, oppure clicca la lente nella barra dei menu e scegli *Apri Scova*.
2. Scrivi il titolo e controlla che quello evidenziato sia giusto.
3. Premi **Invio**. Se qBittorrent è chiuso, Scova lo avvia minimizzato, senza disturbarti.

La scorciatoia si cambia dall'icona nella barra dei menu → *Configurazione…*.

### Cosa puoi scrivere

| Scrivi | Ottieni |
|---|---|
| `nosferatu 1922` | Il film di quell'anno |
| `titolo ita` | La versione in italiano (senza indicazioni: lingua originale) |
| `titolo s2` | La stagione 2 |
| `titolo s1-3` | Le stagioni da 1 a 3 |
| `titolo s2e5` | Un solo episodio |
| `titolo tutte` | Tutte le stagioni |

Se di una serie non indichi la stagione, te la chiede.

### Tasti

| Tasto | Cosa fa |
|---|---|
| ↑ ↓ | Sceglie il titolo |
| Tab | Passa da Qualità a Velocità |
| Invio | Scarica |
| Esc | Chiude |

## Come sceglie

- **Qualità** (predefinita): 4K se c'è, altrimenti 1080p, con almeno 10 seed.
- **Velocità**: il download più rapido, ma sempre almeno in 1080p e con 20 seed.
- **Scarta** le versioni registrate al cinema, i falsi, i video troppo compressi e i formati che molte TV non leggono (AV1, 3D, dischi interi).
- **Per le serie** preferisce la stagione completa. Passa ai singoli episodi solo se sono migliori o più veloci.

Ti chiede conferma solo se manca spazio sul disco o se i seed sono troppo pochi. Se un titolo non è ancora uscito in buona qualità, premi **Avvisami quando esce**: Scova ricontrolla ogni 6 ore.

## Se qualcosa non va

| Problema | Soluzione |
|---|---|
| "Manca qualcosa per cercare" | Icona nella barra dei menu → *Configurazione…*: il cerchio vuoto indica cosa sistemare. |
| "Nessuna fonte ha risposto" | Controlla la connessione. Alcune reti e alcuni provider bloccano i siti usati dai plugin. |
| La scorciatoia non apre Scova | Forse la usa già un'altra app: cambiala in *Configurazione…*. |
| Trova pochi risultati | Aggiungi altri plugin di ricerca in qBittorrent: Scova li usa automaticamente. |
| Non vedo l'icona nella barra dei menu | Su alcuni Mac la nasconde il notch: usa la scorciatoia o riapri Scova da Applicazioni. |

## Aggiornare e disinstallare

**Aggiornare:** ripeti il comando di installazione. Impostazioni e titoli in attesa restano.

**Disinstallare:** dall'icona nella barra dei menu togli la spunta ad *Avvia al login* e scegli *Esci*, poi sposta Scova nel Cestino. Per cancellare anche i suoi dati, elimina la cartella `~/Library/Application Support/Scova`.

## Cosa fa sul tuo Mac

- **Parte al login**, perché la scorciatoia funzioni sempre. Si disattiva dal suo menu.
- **Dati inviati:** il testo che scrivi va al catalogo pubblico [Cinemeta](https://v3-cinemeta.strem.io) per riconoscere il titolo, e poi ai siti dei tuoi plugin. Nient'altro: nessuna statistica e nessun account.
- **qBittorrent:** se lo avvia Scova, imposta temporaneamente l'avvio minimizzato e rimette la tua scelta quando lo chiudi. Non modifica altro.

## Uso responsabile

Scova non ospita e non distribuisce contenuti, e non sa se un'opera è protetta da diritto d'autore. Usala solo per ciò che hai il diritto di scaricare, come opere di pubblico dominio o con licenza libera. La responsabilità è di chi la usa.

## Per chi sviluppa

Serve Xcode 16 o successivo.

```bash
swift test               # prove automatiche
./build.sh               # crea dist/Scova.app e dist/Scova.zip
./build.sh --installa    # e la installa
```

Per pubblicare una versione basta un tag: `git tag v1.0.1 && git push --tags`. GitHub compila l'app e la aggiunge alle release.

Licenza [MIT](LICENSE). Scova è un progetto indipendente, non affiliato a qBittorrent.
