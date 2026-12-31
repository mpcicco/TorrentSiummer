<h1 align="center">TorrentSiummer</h1>

<p align="center"><b>Dici cosa vuoi vedere. Il torrent migliore lo trova lui.</b></p>

<p align="center"><img src="docs/elenco.png" width="666" alt="Scrivi “nosferatu” e compare l'elenco dei film con quel nome, con locandina e anno"></p>

<p align="center"><b>Scegli, premi Invio, e pochi secondi dopo:</b></p>

<p align="center"><img src="docs/download.png" width="666" alt="In download: Nosferatu (1922), 1080p Remux, 27,9 GB, 39 seed"></p>

<p align="center">
<a href="#installazione"><b>Installalo</b></a> · <a href="#cosa-puoi-scrivere"><b>Cosa puoi scrivere</b></a> · <a href="#se-qualcosa-non-va"><b>Aiuto</b></a>
</p>

Basta scorrere cinquanta risultati per capire quale non è un falso, quanti seed ha e se si vede bene. TorrentSiummer cerca con i plugin del tuo qBittorrent, confronta tutto e avvia il download giusto.

- ⚡️ **Sempre a portata di tasti.** Una scorciatoia lo apre sopra qualsiasi app.
- 🏆 **Sceglie bene.** 4K se c'è, mai sotto il 1080p, niente riprese dal cinema né falsi.
- 📺 **Capisce le serie.** `titolo s2` e scarica la stagione intera.
- 🔔 **Ti avvisa.** Non è ancora uscito in buona qualità? Continua a controllare lui.
- 🧹 **Fa ordine.** Elimini un film dalla tua cartella e sparisce anche da qBittorrent.
- 💾 **Libera spazio.** Premi i GB liberi: scegli film e stagioni da eliminare e, se vuoi, svuota anche il Cestino.
- 🛡️ **Blocca i falsi.** Se nel torrent c'è un programma o un archivio al posto del video, lo toglie e ti avvisa.
- 🤫 **Non disturba.** qBittorrent parte minimizzato e tu continui a fare altro.

Gratis, senza account e senza abbonamenti.

## Installazione

Servono un **Mac con macOS 14 o successivo** e [**qBittorrent**](https://www.qbittorrent.org/download). Non funziona su Windows e Linux.

**1.** Apri l'app **Terminale** (⌘ Spazio, scrivi "Terminale", Invio), incolla questa riga e premi Invio:

```bash
curl -fsSL https://raw.githubusercontent.com/mpcicco/TorrentSiummer/main/install.sh | bash
```

**2.** Si apre la guida: controlla cosa manca e ti dice come rimediare. I passaggi si spuntano da soli.

<p align="center"><img src="docs/configurazione.png" width="520" alt="La finestra di configurazione, con i passaggi completati e quelli da fare"></p>

**3.** Premi **Inizia a usare TorrentSiummer**. Da ora si apre con **⌃⌥⌘ S** (Control + Opzione + Comando + S).

<details>
<summary><b>I passaggi della guida, spiegati</b></summary>

| Passaggio | Cosa fare se manca |
|---|---|
| **qBittorrent** | Scaricalo, trascinalo in Applicazioni e aprilo una volta. |
| **Python** | Premi *Installa Python* e conferma nella finestra di macOS. Sono gli strumenti gratuiti di Apple: il download può essere lungo. |
| **Motore di ricerca** | In qBittorrent: menu *Visualizza → Motore di ricerca* (in inglese *View → Search Engine*). |
| **Plugin di ricerca** | In qBittorrent, scheda *Ricerca*: *Estensioni ricerca…* in basso a destra, poi *Verifica aggiornamenti* (in inglese *Search plugins… → Check for updates*). Installa i plugin ufficiali. |
| **Cartella di film e serie** | Facoltativo. Scegli la cartella dove tieni i download: quando elimini qualcosa da lì, viene tolto anche da qBittorrent. Serve riavviare qBittorrent una volta. |
| **Blocco dei falsi** | Facoltativo. Premi *Attiva* e riavvia qBittorrent una volta. Se hai scelto la cartella è già attivo. |

</details>

<details>
<summary><b>Installarlo senza Terminale</b></summary>

1. Scarica [TorrentSiummer.zip](https://github.com/mpcicco/TorrentSiummer/releases/latest/download/TorrentSiummer.zip) e aprilo con un doppio clic.
2. Trascina **TorrentSiummer** nella cartella Applicazioni e aprilo. macOS lo blocca, perché non è registrato presso Apple (richiede un abbonamento a pagamento): chiudi l'avviso.
3. Vai in **Impostazioni di Sistema → Privacy e sicurezza**, scorri in basso e premi **Apri comunque**. Serve solo la prima volta.

</details>

## Cosa puoi scrivere

| Scrivi | Ottieni |
|---|---|
| `nosferatu 1922` | Il film di quell'anno |
| `il diavolo veste prada` | La versione in italiano: l'audio segue la lingua in cui scrivi il titolo (anche francese, spagnolo e tedesco) |
| `the devil wears prada` | La versione in lingua originale |
| `titolo ita` | La versione in italiano, comunque sia scritto il titolo |
| `titolo in lingua originale` | L'audio originale, anche se il titolo è scritto in italiano |
| `titolo sub ita` | Audio originale, con precedenza a chi ha i sottotitoli in italiano |
| `titolo s2` | La stagione 2 |
| `titolo s1-3` | Le stagioni da 1 a 3 |
| `titolo s2e5` | Un solo episodio |
| `titolo tutte` | Tutte le stagioni |

Mentre scrivi, le etichette sotto il campo mostrano cosa ha capito: audio, sottotitoli e stagione. Se una non compare, quella parola è finita nel titolo.

**↑ ↓** scelgono il titolo (o cliccalo), **Tab** passa da Qualità a Velocità, **Invio** scarica quello scelto: finché non ne scegli uno non parte niente. **Esc** chiude.

La **campanella** in basso a destra apre i titoli che stai aspettando: per ognuno vedi se è disponibile, in che qualità e quando è stato controllato. Un pallino verde indica che qualcosa è uscito.

I **GB liberi**, accanto alla campanella, aprono ciò che c'è nella cartella di film e serie: i film uno per uno, le serie divise per stagione. Scegli cosa eliminare e finisce nel Cestino, sparendo anche da qBittorrent. Con *Svuota anche il Cestino* lo spazio si libera subito, ma si cancella tutto il Cestino, anche ciò che c'era già.

## Come sceglie

- **Qualità** (predefinita): 4K se c'è, altrimenti 1080p, con almeno 10 seed.
- **Velocità**: il download più rapido, ma sempre almeno in 1080p e con 20 seed.
- **Scarta** le versioni registrate al cinema, i falsi, i video troppo compressi e i formati che molte TV non leggono (AV1, 3D, dischi interi).
- **Sottotitoli in italiano**: se li chiedi, contano più della risoluzione. Se nessun torrent li indica prende comunque il migliore e te lo dice: a volte ci sono anche se il nome non lo scrive.
- **Riconosce i nomi scritti male**: refusi, titoli tradotti, siti e sigle nel nome, anno mancante. Nel dubbio chiede al catalogo se è la stessa opera o un'altra dal nome simile.
- **Controlla cosa c'è dentro**: il nome può mentire, i file no. Appena qBittorrent ne conosce l'elenco, i file che non sono video, audio, sottotitoli, testi o immagini non vengono scaricati. Se il video manca, il torrent viene tolto, non verrà più proposto e puoi cercarne un altro. Vale solo per i download avviati da TorrentSiummer.
- **Per le serie** preferisce la stagione completa. Passa ai singoli episodi solo se sono migliori o più veloci.

Ti chiede conferma solo se manca spazio sul disco o se i seed sono troppo pochi. Segue regole fisse scritte nel codice: non usa l'intelligenza artificiale.

## Se qualcosa non va

| Problema | Soluzione |
|---|---|
| "Manca qualcosa per cercare" | Icona nella barra dei menu → *Configurazione…*: il cerchio vuoto indica cosa sistemare. |
| "Nessuna fonte ha risposto" | Controlla la connessione. Alcune reti e alcuni provider bloccano i siti usati dai plugin. |
| La scorciatoia non funziona | Forse la usa già un'altra app: cambiala in *Configurazione…*. |
| Non arrivano gli avvisi | *Impostazioni di Sistema → Notifiche → TorrentSiummer*: attiva *Consenti notifiche*. |
| Trova pochi risultati | Aggiungi altri plugin di ricerca in qBittorrent: li usa automaticamente. |
| Non vedi l'icona nella barra dei menu | Su alcuni Mac la nasconde il notch: usa la scorciatoia o riapri l'app da Applicazioni. |

**Aggiornare:** quando esce una nuova versione ti avvisa lui, e basta premere *Aggiorna*. Dalla 1.4.0 e precedenti ripeti una volta il comando di installazione. Impostazioni e titoli in attesa restano.

**Disinstallare:** dall'icona nella barra dei menu togli la spunta ad *Avvia al login* e scegli *Esci*, poi sposta l'app nel Cestino. Per cancellare anche i dati, elimina la cartella `~/Library/Application Support/TorrentSiummer`.

<details>
<summary><b>Cosa fa sul tuo Mac</b></summary>

- **Parte al login**, perché la scorciatoia funzioni sempre. Si disattiva dal suo menu.
- **Dati inviati:** il testo che scrivi va al catalogo pubblico [Cinemeta](https://v3-cinemeta.strem.io) per riconoscere il titolo, e poi ai siti dei tuoi plugin. Al catalogo arrivano anche i titoli dubbi letti nei nomi dei torrent trovati. I codici IMDb dei titoli suggeriti vanno a [Wikidata](https://www.wikidata.org) per avere i titoli tradotti. Una volta al giorno chiede a GitHub se c'è una versione nuova. Nient'altro: nessuna statistica.
- **qBittorrent:** se lo avvia lui, imposta temporaneamente l'avvio minimizzato e rimette la tua scelta quando lo chiudi. Se scegli la cartella di film e serie o attivi il blocco dei falsi, attiva anche la sua interfaccia web, raggiungibile solo dal tuo Mac e con una password casuale; se la usi già, lascia le tue impostazioni.
- **Titoli eliminati:** toglie il download dall'elenco di qBittorrent, senza mai cancellare file. Ignora ciò che sposti o rinomini e i dischi scollegati. Nome e magnet restano in `rimossi.json`, nella cartella dei dati.
- **Pulizia:** ciò che elimini dall'elenco va sempre nel Cestino. Per svuotarlo passa dal Finder: la prima volta macOS ti chiede il permesso.
- **Falsi:** toglie il torrent insieme a ciò che ha scaricato, ma solo se lo ha appena aggiunto TorrentSiummer.

</details>

<details>
<summary><b>Per chi sviluppa</b></summary>

Serve Xcode 16 o successivo.

```bash
swift test               # prove automatiche
./build.sh               # crea l'app e lo zip in dist/
./build.sh --installa    # e la installa
```

Per pubblicare una versione basta un tag: `git tag v1.8.0 && git push --tags`. GitHub compila l'app e la aggiunge alle release: chi ha già l'app riceve l'avviso entro un giorno.

</details>

## Uso responsabile

TorrentSiummer non ospita e non distribuisce contenuti, e non sa se un'opera è protetta da diritto d'autore. Usalo solo per ciò che hai il diritto di scaricare, come opere di pubblico dominio o con licenza libera. La responsabilità è di chi lo usa.

Licenza [MIT](LICENSE). Progetto indipendente, non affiliato a qBittorrent.
