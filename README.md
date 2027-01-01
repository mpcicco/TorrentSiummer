<h1 align="center">TorrentSiummer</h1>

<p align="center"><b>Dici cosa vuoi vedere. Il torrent migliore lo trova lui.</b></p>

<p align="center"><img src="docs/elenco.png" width="666" alt="Scrivi “nosferatu” e compare l'elenco dei film con quel nome, con locandina e anno"></p>

<p align="center"><b>Scegli, premi Invio, e pochi secondi dopo:</b></p>

<p align="center"><img src="docs/download.png" width="666" alt="In download: Nosferatu (1922), 1080p Remux, 27,9 GB, 39 seed"></p>

<p align="center">
<a href="#installazione"><b>Installalo</b></a> · <a href="#cosa-sa-fare"><b>Cosa sa fare</b></a> · <a href="#cosa-puoi-scrivere"><b>Cosa puoi scrivere</b></a> · <a href="#se-qualcosa-non-va"><b>Aiuto</b></a>
</p>

Basta scorrere cinquanta risultati per capire quale non è un falso, quanti seed ha e se si vede bene. TorrentSiummer cerca con i plugin del tuo qBittorrent, confronta tutto e avvia il download giusto.

- ⚡️ **Sempre a portata di tasti.** Una scorciatoia lo apre sopra qualsiasi app.
- 🏆 **Sceglie bene.** 4K se c'è, mai sotto il 1080p, niente riprese dal cinema né falsi.
- 📺 **Capisce le serie.** `titolo s2` e scarica la stagione intera.
- 🇮🇹 **Parla la tua lingua.** Scrivi il titolo in italiano e cerca la versione in italiano.
- 💾 **Libera spazio.** Scegli film e stagioni che non ti servono più e li elimina.
- 🔔 **Ti avvisa.** Non è ancora uscito in buona qualità? Continua a controllare lui.
- 🛡️ **Blocca i falsi.** Se nel torrent c'è un programma al posto del video, lo toglie.
- 🧹 **Fa ordine.** Elimini un film dalla tua cartella e sparisce anche da qBittorrent.
- 🏁 **Chiude quando ha finito.** Toglie da qBittorrent i download completati e, dopo l'ultimo, lo chiude.
- 🤫 **Non disturba.** qBittorrent parte minimizzato e tu continui a fare altro.
- ✨ **Si aggiorna con un clic.** Quando esce una versione nuova compare *Aggiorna*.

Gratis, senza account e senza abbonamenti.

## Cosa sa fare

### Cerca nella tua lingua

<p align="center"><img src="docs/italiano.png" width="666" alt="Scrivendo “la notte dei morti viventi” l'elenco mostra i titoli in italiano, con l'originale accanto all'anno, e l'etichetta “Audio italiano, dal titolo”"></p>

Scrivi il titolo in italiano e cerca la versione con l'audio italiano; scrivilo in inglese e cerca quella originale. Vale anche per francese, spagnolo e tedesco. L'etichetta sotto il campo ti dice cosa ha capito, e se nella tua lingua non c'è nulla ti propone di cercare in lingua originale.

### Libera spazio

<p align="center"><img src="docs/pulizia.png" width="666" alt="L'elenco “Scegli cosa eliminare”: le stagioni di una serie e i film, ognuno con il suo peso, la casella “Svuota anche il Cestino” e il pulsante “Elimina 66,5 GB”"></p>

Premi i **GB liberi** in basso: vedi cosa occupa la tua cartella, con i film uno per uno e le serie divise per stagione. Quello che elimini va nel Cestino e sparisce anche da qBittorrent. Se di una raccolta togli una sola stagione, le altre restano.

Lo spazio si libera quando svuoti il Cestino. Con **Svuota anche il Cestino** lo fa subito lui, ma attenzione: cancella *tutto* il Cestino, anche ciò che c'era già.

### Ti avvisa quando esce

<p align="center"><img src="docs/attesa.png" width="666" alt="Titoli in attesa: uno è disponibile con il pulsante Scarica, gli altri due non ancora"></p>

Se un titolo non è ancora uscito in buona qualità, scegli **Avvisami quando esce**: controlla da solo ogni 6 ore e ti manda una notifica. La **campanella** apre i titoli che aspetti, con qualità, peso e ultimo controllo. Il pallino verde dice che qualcosa è uscito.

### Blocca i falsi

<p align="center"><img src="docs/falso.png" width="666" alt="Era un falso: il torrent non conteneva un video ma un file .exe ed è stato tolto da qBittorrent. Pulsante “Cerca un'altra versione”"></p>

Il nome di un torrent può mentire, i file no. Appena si sa cosa contiene, se il video manca lo toglie, non te lo propone più e ti fa cercare un'altra versione. Si attiva nella guida, al passaggio 6.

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
| **Cartella di film e serie** | Facoltativo. Scegli la cartella dove tieni i download: quando elimini qualcosa da lì, viene tolto anche da qBittorrent. È anche la cartella che vedi in *Libera spazio*. Serve riavviare qBittorrent una volta. |
| **Blocco dei falsi** | Facoltativo. Premi *Attiva* e riavvia qBittorrent una volta. Se hai scelto la cartella o la chiusura a fine download è già attivo. |
| **Chiusura a fine download** | Facoltativo. Premi *Attiva*: i download finiti spariscono dall'elenco di qBittorrent e, dopo l'ultimo, qBittorrent si chiude. Può servire riavviarlo una volta. |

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

In *Libera spazio* **↑ ↓** scorrono e **Spazio** seleziona. Per eliminare serve un clic: lì Invio non fa niente.

## Come sceglie

- **Qualità** (predefinita): la versione che si vede meglio, con almeno 10 seed. Di solito è in 4K, ma guarda anche quanto è compressa: un 4K troppo leggero vale meno di un buon 1080p. Tra due che si vedono uguali prende quella che si scarica prima.
- **Velocità**: il download più rapido, ma sempre almeno in 1080p e con 20 seed.
- **Scarta** le versioni registrate al cinema, i falsi, i video troppo compressi e i formati che molte TV non leggono (AV1, 3D, dischi interi).
- **Sottotitoli in italiano**: se li chiedi, contano più della risoluzione. Se nessun torrent li indica prende comunque il migliore e te lo dice: a volte ci sono anche se il nome non lo scrive.
- **Riconosce i nomi scritti male**: refusi, titoli tradotti, siti e sigle nel nome, anno mancante. Nel dubbio chiede al catalogo se è la stessa opera o un'altra dal nome simile.
- **Controlla cosa c'è dentro**: il nome può mentire, i file no. Appena qBittorrent ne conosce l'elenco, i file che non sono video, audio, sottotitoli, testi o immagini non vengono scaricati. Se il video manca, il torrent viene tolto, non verrà più proposto e puoi cercarne un altro. Vale solo per i download avviati da TorrentSiummer.
- **Per le serie** preferisce la stagione completa. Passa ai singoli episodi solo se sono migliori o più veloci.

Ti chiede conferma solo se i seed sono troppo pochi o se manca spazio sul disco: in quel caso propone la migliore tra quelle che ci stanno, o la più veloce se hai scelto Velocità. Segue regole fisse scritte nel codice: non usa l'intelligenza artificiale.

## Se qualcosa non va

| Problema | Soluzione |
|---|---|
| "Manca qualcosa per cercare" | Icona nella barra dei menu → *Configurazione…*: il cerchio vuoto indica cosa sistemare. |
| "Nessuna fonte ha risposto" | Controlla la connessione. Alcune reti e alcuni provider bloccano i siti usati dai plugin. |
| La scorciatoia non funziona | Forse la usa già un'altra app: cambiala in *Configurazione…*. |
| Non arrivano gli avvisi | *Impostazioni di Sistema → Notifiche → TorrentSiummer*: attiva *Consenti notifiche*. |
| Il Cestino non si svuota | *Impostazioni di Sistema → Privacy e sicurezza → Automazione*: sotto TorrentSiummer attiva *Finder*. |
| Trova pochi risultati | Aggiungi altri plugin di ricerca in qBittorrent: li usa automaticamente. |
| Non vedi l'icona nella barra dei menu | Su alcuni Mac la nasconde il notch: usa la scorciatoia o riapri l'app da Applicazioni. |

**Aggiornare:** quando esce una nuova versione ti avvisa lui, e basta premere *Aggiorna*. Dalla 1.4.0 e precedenti ripeti una volta il comando di installazione. Impostazioni e titoli in attesa restano.

**Disinstallare:** dall'icona nella barra dei menu togli la spunta ad *Avvia al login* e scegli *Esci*, poi sposta l'app nel Cestino. Per cancellare anche i dati, elimina la cartella `~/Library/Application Support/TorrentSiummer`.

<details>
<summary><b>Cosa fa sul tuo Mac</b></summary>

- **Parte al login**, perché la scorciatoia funzioni sempre. Si disattiva dal suo menu.
- **Dati inviati:** il testo che scrivi va al catalogo pubblico [Cinemeta](https://v3-cinemeta.strem.io) per riconoscere il titolo, e poi ai siti dei tuoi plugin. Al catalogo arrivano anche i titoli dubbi letti nei nomi dei torrent trovati. I codici IMDb dei titoli suggeriti vanno a [Wikidata](https://www.wikidata.org) per avere i titoli tradotti. Una volta al giorno chiede a GitHub se c'è una versione nuova. Nient'altro: nessuna statistica.
- **qBittorrent:** se lo avvia lui, imposta temporaneamente l'avvio minimizzato e rimette la tua scelta quando lo chiudi. Se scegli la cartella di film e serie o attivi il blocco dei falsi o la chiusura a fine download, attiva anche la sua interfaccia web, raggiungibile solo dal tuo Mac e con una password casuale; se la usi già, lascia le tue impostazioni.
- **Titoli eliminati:** toglie il download dall'elenco di qBittorrent, senza mai cancellare file. Ignora ciò che sposti o rinomini e i dischi scollegati. Nome e magnet restano in `rimossi.json`, nella cartella dei dati.
- **Chiusura a fine download:** vale per tutti i download, anche quelli aggiunti a mano. I file restano dove sono, ma tolti dall'elenco non vengono più condivisi. qBittorrent resta aperto se un download è ancora in corso o in errore, e se lo apri tu senza che finisca niente; quelli in pausa non contano.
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

Per pubblicare una versione basta un tag: `git tag v1.9.0 && git push --tags`. GitHub compila l'app e la aggiunge alle release: chi ha già l'app riceve l'avviso entro un giorno.

</details>

## Uso responsabile

TorrentSiummer non ospita e non distribuisce contenuti, e non sa se un'opera è protetta da diritto d'autore. Usalo solo per ciò che hai il diritto di scaricare, come opere di pubblico dominio o con licenza libera. La responsabilità è di chi lo usa.

Licenza [MIT](LICENSE). Progetto indipendente, non affiliato a qBittorrent.
