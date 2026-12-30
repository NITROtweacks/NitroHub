# BoosterPRO

**BoosterPRO** è una suite di ottimizzazione per Windows 10 e Windows 11 scritta in PowerShell con interfaccia grafica WinForms (`BoosterPRO Hub - 5.0.2`).

Da un'unica finestra permette di:

- applicare tweak di **registro, performance, privacy, gaming, sistema e CPU** con controllo dello stato attuale;
- ottimizzare la **rete** (stack TCP/IP, throttle, QoS, Nagle, IPv6, DNS client, reset stack);
- **debloattare** Windows rimuovendo app preinstallate, task e servizi di telemetria e componenti Win32 come Edge e OneDrive;
- **reinstallare** app Microsoft e di terze parti tramite `winget`.

Non richiede installazione: si avvia con il doppio clic su `BoosterPRO_Avvio.bat`.

---

## Requisiti

- Windows 10 o Windows 11
- Windows PowerShell 5.1 (incluso in Windows)
- Privilegi di amministratore (per l'intera suite)
- Connessione a Internet solo per la sezione **SOFTWARE** (scarica `winget` se mancante e installa i pacchetti)
- Riavvio del PC per completare alcuni tweak (nessun riavvio automatico dalla GUI)

---

## Avvio

Avvia `BoosterPRO_Avvio.bat`:

1. sblocca gli script `.ps1` e `.bat` (`Unblock-File`);
2. richiede i permessi di amministratore (UAC);
3. imposta PowerShell come programma predefinito per i file `.ps1` dell'utente corrente;
4. mostra il menu:
   - **[1] GUI** → avvia `BoosterPRO_Start.ps1` (`BoosterPRO Hub`);
   - **[2] noGUI** → avvia `reg.ps1` da riga di comando, con scelta tra applicazione silenziosa di tutti i tweak o menu interattivo.

In alternativa, puoi lanciare direttamente gli script da PowerShell come amministratore:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\BoosterPRO_Start.ps1
```

---

## Interfaccia grafica

La sidebar contiene quattro sezioni: **REGISTRO**, **INTERNET**, **DEBLOAT** e **SOFTWARE**. La GUI parte su **REGISTRO**. Se ci sono modifiche selezionate non ancora applicate, il cambio sezione viene bloccato con un avviso.

### REGISTRO

**28 tweak** divisi per categoria, con selezione singola (`seleziona` / `SELEZIONATO`), pannello **DETTAGLI** con descrizione PRO/CONTRO e pulsanti `SELEZIONA TUTTO`, `SELEZIONA CONSIGLIATI` (15 tweak consigliati) e `DESELEZIONA TUTTO`.

Pallini di stato accanto a ogni tweak (con tooltip e conteggio dettagliato):

| Colore | Significato |
|--------|-------------|
| Verde | **Applicato** |
| Giallo | **Parziale** |
| Grigio | **Default / non applicato** |
| Rosso | **Valori presenti ma diversi** |

I tweak non compatibili con l'hardware o il sistema rilevato (CPU Intel/AMD, Windows 11, RAM) vengono disabilitati automaticamente.

| Categoria | Tweak |
|-----------|-------|
| **PERFORMANCE** | Kernel Timer Resolution · Multitasking (Snap/Alt+Tab/Focus) · RAM Cleaner Automatico · Piano Prestazioni Eccellenti |
| **PRIVACY** | Blocca Driver Windows Update · Disattiva P2P Updates · Disattiva Bing Search · Disattiva App Suggerite/Annunci · Disattiva AI/Copilot · Disabilita Servizio Stampa |
| **GAMING** | Disattiva Game Bar/DVR · Disattiva Tasti Permanenti |
| **SISTEMA** | Menu Contestuale Classico · Ribbon Classico Esplora File · Blocca Reinstallazione Edge · Disattiva Sfocatura Blocco · Secondi Orologio Taskbar · Disabilita Indicizzazione Windows Search · Disabilita USB Selective Suspend · Forza Sleep S3 (tradizionale) · Nascondi OneDrive da Esplora File · Disabilita Animazioni Non Essenziali · Bypass TPM/Secure Boot |
| **CPU** | Disabilita TSX (Intel) · Boost CPU Aggressivo (Intel) · Disabilita HPET (AMD) · Core Parking Off (AMD) · Forza Unload DLL (RAM < 4GB) |

La riga **AI** espone 5 sotto-opzioni selezionabili singolarmente:

- Copilot + rimozione app Copilot
- Recall / Richiamo (snapshot)
- Click to Do (Azioni con un clic)
- Agente AI nelle Impostazioni
- Funzioni AI in Paint

L'applicazione esegue `reg.ps1` in modalità silenziosa con i soli ID selezionati, mostra il log in tempo reale e aggiorna i pallini dei tweak applicati.

> **Nota:** `reg.ps1` applica sempre anche un blocco di base di privacy/telemetria (disattivazione telemetria, task di raccolta dati, servizio `DiagTrack`, estensioni file visibili, highlights nella ricerca), indipendentemente dai tweak selezionati. Prima di applicare crea il punto di ripristino `Pre_Ottimizzazione_Registro`.

### INTERNET

**8 tweak** di rete con gli stessi pallini di stato e la stessa legenda della sezione REGISTRO. I valori predefiniti noti di Windows vengono mostrati in grigio (`Default / non applicato`) invece che in rosso; `NETRESET` è sempre grigio perché è un'azione singola senza stato persistente.

| Tweak | Cosa fa |
|-------|---------|
| **Ottimizzazione TCP/IP Completa** (`AUTOTUNE`) | Template TCP `Internet` (auto-tuning normal, ScalingHeuristics/ECN/Timestamps/Chimney off, CTCP, RSS/RSC on), Max SYN 2, NonSack off, RTO 2000/300 ms, TTL 64, MTU 1500 IPv4/IPv6, Checksum Offload e LSO disattivati, Nagle off, MSMQ `TCPNoDelay` |
| **Max Connessioni + Priorità** (`SCALING`) | Max connessioni HTTP a 10 per `explorer.exe`/`iexplore.exe`, priorità ServiceProvider (Local 4, Hosts 5, DNS 6, NetBT 7) |
| **Throttling + QoS + Memoria/Porte** (`THROTTLING`) | `NetworkThrottlingIndex` disabilitato, `SystemResponsiveness` 0, QoS `NonBestEffortLimit` 0 e `Do not use NLA` 1, `LargeSystemCache` 0, `LanmanServer` Size 1, MSMQ `TCPNoDelay` 1, `MaxUserPort` 65534, `TcpTimedWaitDelay` 30 |
| **Reset Stack TCP/IP** (`NETRESET`) | `winsock reset`, `ip reset`, `flushdns`, `renew`; disconnessione momentanea e riavvio consigliato |
| **Disabilita Algoritmo di Nagle** (`NAGLE`) | Per ogni adapter: `TcpAckFrequency` 1, `TCPNoDelay` 1, `TcpDelAckTicks` 0; MSMQ `TCPNoDelay` 1 (già incluso in AUTOTUNE) |
| **Rete Avanzata Gaming** (`GAMING_NET`) | Disattiva Interrupt Moderation sugli adapter attivi che espongono la proprietà |
| **Disabilita IPv6** (`IPV6`) | Disattiva il binding `ms_tcpip6` su tutti gli adapter (può rompere servizi moderni) |
| **Client DNS (Manuale)** (`DNSCLIENT`) | Imposta il servizio `Dnscache` su Manuale (`Start = 3`) |

Dettagli utili:

- Checksum Offload e LSO vengono modificati solo sugli adapter che espongono davvero queste impostazioni; gli adapter virtuali (VPN, Bluetooth, Wi-Fi senza supporto, ecc.) vengono saltati.
- L'MTU viene portato a 1500 solo se l'interfaccia ha un valore corrente pari o superiore a 1500 (PPPoE e VPN con MTU inferiore restano invariati).
- In `NETRESET` l'exit code 1 di `ip reset` (chiave protetta) viene gestito come caso benigno.
- Lo stato viene ricalcolato dopo un'applicazione riuscita e mostrato nel tooltip di ogni pallino.

### DEBLOAT

Tre sotto-schede per la rimozione delle app:

| Scheda | Contenuto |
|--------|-----------|
| **Bloatware Comune** | 16 app preinstallate (Notizie Bing, Assistenza, Suggerimenti Windows, Solitario, Hub di Feedback, Mappe, Groove Musica, Film e TV, Persone, Cortana, Meteo Bing, Skype, Phone Link, Family Safety, Clipchamp...) |
| **App Potenzialmente Utili** | 15 app utili se usate (Sticky Notes, Sveglie, Fotocamera, Registratore Suoni, To Do, Outlook, Posta e Calendario, Assistenza Rapida, componenti Xbox...) |
| **Win32 / Altro** | Microsoft Edge (richiede riavvio) e Microsoft OneDrive |

- Le app non installate sono grigie e non selezionabili; le app bloatware installate sono pre-selezionate.
- Lo stato `Installata` / `Non installata` viene letto all'avvio della GUI.
- La rimozione termina i processi dell'app, usa `Remove-AppxPackage -AllUsers` (con fallback per-utente sui build più vecchi) e rimuove anche il pacchetto provisioned.
- `RIMUOVI SELEZIONATE` esegue, quando c'è almeno un'app selezionata:
  - rimozione delle app selezionate;
  - disattivazione di 16 task pianificati di telemetria;
  - disattivazione dei servizi `diagnosticshub.standardcollector.service`, `DiagTrack` e `dmwappushservice`;
  - disattivazione di `SysMain` solo se il disco di sistema è un SSD (su HDD viene mantenuto);
  - import di `src\fotoenable.reg`;
  - rimozione di Edge e/o OneDrive se selezionati;
  - riavvio di Esplora File.

Sotto il log sono disponibili le utilità **EDGE / WEBVIEW2**:

- `OTTIMIZZA EDGE` — applica policy Edge di risparmio risorse (Efficiency Mode, Startup Boost e Background Mode disattivati, accelerazione hardware attiva, ecc.);
- `OTTIMIZZA WEBVIEW2` — imposta `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` con Efficiency Mode e limite renderer, più policy WebView2;
- `PULISCI CACHE WEBVIEW2` — chiude i processi `msedgewebview2` e svuota le cache `EBWebView` (`Default\Cache`, `Code Cache`, `GPUCache`).

### SOFTWARE

Due sotto-schede:

- **App Microsoft** — 20 ID Microsoft Store (app Microsoft preinstallate o rimosse dal debloat);
- **Terze Parti** — 32 ID `winget` (browser, utility, gaming, media, sviluppo, ecc.).

Comportamento:

- all'avvio lo stato `Installata` / `Non installata` viene ricavato da `winget list`;
- le app già installate sono verdi e non selezionabili;
- `INSTALLA SELEZIONATE` esegue `src\installer.ps1 -Silent -ApplyOnly @(...)`, che installa in silenzio tramite `winget` (`--exact --silent`, accordi accettati automaticamente);
- gli ID del Microsoft Store usano `--source msstore`;
- se `winget` non è presente, l'installer tenta di scaricarlo e installarlo automaticamente (richiede Internet).

---

## Modalità noGUI (`reg.ps1`)

`reg.ps1` è il motore dei tweak di registro e può essere usato anche da riga di comando.

```powershell
# Menu interattivo (Si/No con dettagli per ogni tweak)
powershell -ExecutionPolicy Bypass -File .\reg.ps1

# Tutti i tweak in silenzio, senza riavvio automatico
powershell -ExecutionPolicy Bypass -File .\reg.ps1 -Silent

# Solo alcuni tweak
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '.\reg.ps1' -Silent -ApplyOnly @('KERNEL','WUDO','BINGSEARCH')"

# Tweak AI con sotto-opzioni specifiche
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '.\reg.ps1' -Silent -ApplyOnly @('AI') -AiOptions @('COPILOT','RECALL','CLICKTODO')"
```

Parametri:

| Parametro | Descrizione |
|-----------|-------------|
| `-Silent` | Salta il menu interattivo, nessun riavvio automatico. Senza `-ApplyOnly` applica tutti i tweak mappati. |
| `-ApplyOnly <ID...>` | Applica solo i tweak indicati (più il blocco di base privacy/telemetria). |
| `-AiOptions <ID...>` | Sotto-opzioni AI: `COPILOT`, `RECALL`, `CLICKTODO`, `SETTINGS_AI`, `PAINT_AI`. Se omesso e `AI` è selezionato, applica tutte le sotto-opzioni. |

ID accettati da `-ApplyOnly`:

```text
KERNEL MULTITASKING RAM_SCHED ULTIMATE_PERF WINUPDATE WUDO BINGSEARCH
SUGGESTED_APPS AI PRINTER GAMEBAR STICKYKEYS CLASSIC_CTX CLASSIC_RIBBON
BLOCK_EDGE LOCKSCREEN_BLUR TASKBAR_SEC INDEXING USB_STANDBY S3_SLEEP
HIDE_ONEDRIVE ANIMATIONS BYPASS_CHECK INTEL_TSX INTEL_BOOST AMD_HPET
AMD_CORE_PARK UNLOADDLL
```

In più, solo in noGUI è disponibile `DESKTOP_ICONS` (mostra le icone classiche Questo PC/Rete sul desktop).

Note sulla modalità interattiva:

- prima di applicare attiva il ripristino di sistema su `C:` e crea il punto di ripristino `Pre_Ottimizzazione_Registro`;
- alla fine avvia `src\debloat.ps1` (GUI Debloat standalone) e pianifica il riavvio del PC dopo 60 secondi;
- se esiste il file marcatore `REG_OPTIMIZER_COMPLETED`, chiede conferma prima di rieseguire.

In modalità `-Silent` non c'è riavvio automatico: riavvia manualmente quando vuoi. La GUI usa sempre `-Silent`.

---

## Altri script in `src`

| File | Funzione |
|------|----------|
| `internet.ps1` | Motore dei tweak INTERNET (usato dalla GUI e richiamabile con `-Silent -ApplyOnly @('ID')`) |
| `installer.ps1` | Installer `winget` per SOFTWARE (usato dalla GUI e disponibile anche come GUI standalone) |
| `debloat.ps1` | GUI Debloat standalone v2.3 (avviata dal menu interattivo di `reg.ps1`) |
| `dns.ps1` | DNS Benchmark V2.0 standalone: testa Google, Cloudflare, OpenDNS e Quad9 sugli adapter attivi e applica il migliore |
| `free_ram.ps1` | Pulizia working set dei processi configurati; copiato in `%ProgramData%\WindowsOptimizer` dal tweak `RAM_SCHED` |
| `Ottimizza_edge.ps1` | Policy di ottimizzazione Edge |
| `webview_opt.ps1` | Ottimizzazione WebView2 |
| `Pulisci_chache_webview.ps1` | Pulizia cache WebView2 |
| `fotoenable.reg` | Import registro eseguito durante il DEBLOAT |
| `LOGHO 1-3.png` | Loghi usati dalla GUI |

---

## Struttura del progetto

```text
BoosterPRO_Avvio.bat          # Launcher: sblocco script, UAC, menu GUI/noGUI
BoosterPRO_Start.ps1          # GUI BoosterPRO Hub
reg.ps1                       # Motore tweak REGISTRO / noGUI
src/
  internet.ps1                # Motore tweak INTERNET
  installer.ps1               # Installer winget
  debloat.ps1                 # Debloat standalone
  dns.ps1                     # DNS benchmark
  free_ram.ps1                # RAM cleaner per RAM_SCHED
  Ottimizza_edge.ps1
  webview_opt.ps1
  Pulisci_chache_webview.ps1
  fotoenable.reg
  LOGHO 1.png / LOGHO 2.png / LOGHO 3.png
```

---

## Avvertenze

- BoosterPRO modifica registro di sistema, servizi, task pianificati, impostazioni di rete e rimuove app/componenti di Windows. **Usalo a tuo rischio** e solo se sai cosa stai facendo.
- La GUI **non offre un rollback automatico** per ogni singolo tweak: affidati al punto di ripristino di sistema (creato da `reg.ps1` prima dei tweak di registro) o a un backup tuo. Le operazioni di **DEBLOAT** e **SOFTWARE** non creano automaticamente un punto di ripristino.
- Alcuni tweak hanno effetti importanti: disattivano stampa, Game Bar/Xbox, indicizzazione di Windows Search, IPv6, driver di Windows Update, componenti AI/Copilot, app preinstallate, Edge o OneDrive; il bypass TPM/Secure Boot riduce la sicurezza del sistema.
- Diversi tweak richiedono un riavvio per essere completati; Windows Update può ripristinare alcune impostazioni nel tempo.
- Progetto amatoriale, non affiliato a Microsoft. I nomi dei prodotti citati appartengono ai rispettivi proprietari.

---

## 🤝 Contribuire
Hai un'idea per migliorare NitroHub o hai trovato un bug?
1. Apri una **Issue** per segnalare problemi o proporre nuove funzioni.
2. Fai un **Fork** del repository e invia una **Pull Request** se vuoi contribuire direttamente al codice.

## 📄 Licenza
Questo progetto è distribuito sotto licenza **GNU General Public License v3.0 (GPLv3)**. Consulta il file `LICENSE` per maggiori dettagli.

