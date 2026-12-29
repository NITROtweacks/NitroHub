#Requires -RunAsAdministrator
param(
    [string[]]$ApplyOnly = @(),      # ID tweak da applicare ("WINUPDATE","KERNEL","GAME_NET", ...)
    [switch]$Silent,                  # Modalita' headless: salta menu, non riavvia
    [string[]]$AiOptions = @()        # Sotto-opzioni AI: COPILOT, RECALL, CLICKTODO, SETTINGS_AI, PAINT_AI (vuoto = tutte)
)

# ===================================================================
# === CONTROLLO DIRITTI DI AMMINISTRATORE ===
# ===================================================================
function Test-IsAdmin {
    $currentUser = New-Object Security.Principal.WindowsPrincipal $([Security.Principal.WindowsIdentity]::GetCurrent())
    return $currentUser.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-IsAdmin)) {
    Write-Warning "Richiesta dei privilegi di amministratore in corso..."
    try {
        $scriptPath = $MyInvocation.MyCommand.Path
        $argList = "-ExecutionPolicy Bypass -File `"$scriptPath`""
        if ($Silent) { $argList += " -Silent" }
        if ($ApplyOnly.Count -gt 0) { $argList += " -ApplyOnly @(" + (($ApplyOnly | ForEach-Object { "'$_'" }) -join ',') + ")" }
        if ($AiOptions.Count -gt 0) { $argList += " -AiOptions @(" + (($AiOptions | ForEach-Object { "'$_'" }) -join ',') + ")" }
        Start-Process -FilePath "powershell.exe" -ArgumentList $argList -Verb RunAs -ErrorAction Stop
    }
    catch {
        Write-Error "Impossibile riavviare lo script come amministratore. Interruzione."
        Read-Host "Premere Invio per uscire."
    }
    exit
}

# Imposta la directory di lavoro sulla posizione dello script
Push-Location -Path $PSScriptRoot

# Mappatura IDs -> chiavi Tweaks (usato in modalita' -Silent)
$IdToTweakKey = @{
    "WINUPDATE"      = "APPLY_WINUPDATE_TWEAK"
    "WUDO"           = "APPLY_DISABLE_WUDO"
    "BINGSEARCH"     = "APPLY_BINGSEARCH_TWEAK"
    "SUGGESTED_APPS" = "APPLY_SUGGESTED_APPS_TWEAK"
    "GAMEBAR"        = "APPLY_DISABLE_GAMEBAR"
    "LOCKSCREEN_BLUR"= "APPLY_DISABLE_LOCKSCREEN_BLUR"
    "TASKBAR_SEC"    = "APPLY_TASKBAR_SECONDS"
    "STICKYKEYS"     = "APPLY_DISABLE_STICKYKEYS"
    "AI"             = "APPLY_DISABLE_AI"
    "RAM_SCHED"      = "APPLY_RAM_SCHEDULER"
    "MULTITASKING"   = "APPLY_MULTITASKING_TWEAK"
    "KERNEL"         = "APPLY_KERNEL_TWEAKS"
    "PRINTER"        = "APPLY_DISABLE_PRINTER"
    "DESKTOP_ICONS"  = "APPLY_DESKTOP_ICONS"
    "ULTIMATE_PERF"  = "APPLY_ULTIMATE_PERF"
    "INTEL_TSX"      = "APPLY_INTEL_TSX_TWEAK"
    "INTEL_BOOST"    = "APPLY_INTEL_BOOST_TWEAK"
    "AMD_HPET"       = "APPLY_AMD_HPET_TWEAK"
    "AMD_CORE_PARK"  = "APPLY_AMD_CORE_PARKING_TWEAK"
    "UNLOADDLL"      = "APPLY_UNLOADDLL_TWEAK"
    "CLASSIC_CTX"    = "APPLY_CLASSIC_CONTEXT_MENU"
    "CLASSIC_RIBBON" = "APPLY_CLASSIC_RIBBON"
    "BLOCK_EDGE"     = "APPLY_BLOCK_EDGE_CHAT"
    "BYPASS_CHECK"   = "APPLY_BYPASS_CHECKS"
    "INDEXING"       = "APPLY_DISABLE_INDEXING_TWEAK"
    "USB_STANDBY"    = "APPLY_DISABLE_USB_STANDBY_TWEAK"
    "S3_SLEEP"       = "APPLY_FORCE_S3_SLEEP_TWEAK"
    "HIDE_ONEDRIVE"  = "APPLY_HIDE_ONEDRIVE_TWEAK"
    "ANIMATIONS"     = "APPLY_DISABLE_ANIMATIONS_TWEAK"
}

# ===================================================================
# === VARIABILI PER PROGRESSO ===
# ===================================================================
# Aggiornare se si aggiungono/rimuovono sezioni principali di ottimizzazione
$TOTAL_STEPS = 30 
$CURRENT_STEP = 0

function Write-ProgressMessage {
    param(
        [string]$Message
    )
    $script:CURRENT_STEP++
    Write-Progress -Activity "Applicazione Ottimizzazioni" -Status $Message -PercentComplete (($script:CURRENT_STEP * 100) / $script:TOTAL_STEPS)
    if ($Silent) { Write-Host "[$script:CURRENT_STEP/$script:TOTAL_STEPS] $Message" -ForegroundColor Cyan }
}
# ===================================================================
# === FUNZIONE PER IL MENU INTERATTIVO ===
# ===================================================================
function Show-MenuChoice {
    param(
        [string]$Question,
        [string]$Details,
        [bool]$DefaultChoice = $true # $true per 'Si', $false per 'No'
    )

    $title = "Personalizzazione Ottimizzazioni"
    $message = $Question
    $yes = New-Object System.Management.Automation.Host.ChoiceDescription "&Si", "Applica questa ottimizzazione."
    $no = New-Object System.Management.Automation.Host.ChoiceDescription "&No", "Salta questa ottimizzazione."
    $detail = New-Object System.Management.Automation.Host.ChoiceDescription "&Dettagli", "Mostra pro e contro di questa ottimizzazione."
    $choices = [System.Management.Automation.Host.ChoiceDescription[]]($yes, $no, $detail)
    $default = if ($DefaultChoice) { 0 } else { 1 }

    while ($true) {
        $decision = $Host.UI.PromptForChoice($title, $message, $choices, $default)
        switch ($decision) {
            0 { return $true }
            1 { return $false }
            2 {
                Clear-Host
                Write-Host "===================================================================" -ForegroundColor Yellow
                Write-Host "DETTAGLI: $($Question -replace '\?','')" -ForegroundColor White
                Write-Host "===================================================================" -ForegroundColor Yellow
                Write-Host $Details -ForegroundColor Cyan
                Write-Host "===================================================================" -ForegroundColor Yellow
                Read-Host "`nPremere Invio per tornare al menu..."
                Clear-Host
            }
        }
    }
}

# ===================================================================
# === RILEVAMENTO HARDWARE E SISTEMA OPERATIVO (sempre necessario) ===
# ===================================================================
$isLaptop = (Get-CimInstance -ClassName Win32_SystemEnclosure).ChassisTypes | Where-Object { $_ -in 8, 9, 10, 14 }

$cpu = Get-CimInstance Win32_Processor
$cpuManufacturer = $cpu.Manufacturer.Trim()

$totalRamGB = [Math]::Truncate((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)

$osInfo = Get-CimInstance Win32_OperatingSystem
$buildNumber = [int]$osInfo.BuildNumber
$isWin11 = $buildNumber -ge 22000

# ===================================================================
# === MENU INTERATTIVO (solo se NON in modalita' -Silent) ===
# ===================================================================
if (-not $Silent) {
    Clear-Host

    $winVersionName = if ($isWin11) { "Windows 11" } else { "Windows 10" }
    Write-Host "===================================================================" -ForegroundColor Green
    Write-Host "=== MENU DI PERSONALIZZAZIONE DELLE OTTIMIZZAZIONI ===" -ForegroundColor White
    Write-Host "=== Sistema Rilevato: $winVersionName ===" -ForegroundColor Yellow
    Write-Host "===================================================================" -ForegroundColor Green
    Write-Host "Rispondi 'Si' o 'No' alle seguenti domande per personalizzare lo script."
    Write-Host "Per ogni opzione, puoi scegliere 'Dettagli' per visualizzare una descrizione."
    Write-Host ""

    $Tweaks = @{
        APPLY_WINUPDATE_TWEAK         = Show-MenuChoice -Question "Bloccare l'installazione di DRIVER tramite Windows Update?" -DefaultChoice $true -Details @"
PRO:
- Windows Update scarichera' SOLO patch di sicurezza e aggiornamenti per Defender.
- Impedisce a Windows di sovrascrivere i tuoi driver (GPU, Audio) con versioni generiche o vecchie.
- Mantieni il sistema sicuro senza rischiare instabilita' hardware.
CONTRO:
- Dovrai aggiornare i driver manualmente (es. tramite sito NVIDIA/AMD o sito del produttore).
"@
	APPLY_DISABLE_WUDO            = Show-MenuChoice -Question "Disattivare Ottimizzazione Recapito (P2P Updates)?" -DefaultChoice $true -Details @"
PRO:
- Impedisce a Windows di usare la tua banda per inviare aggiornamenti ad altri PC su Internet.
- Migliora la stabilità della connessione (ping) e riduce l'uso dei dati in background.
CONTRO:
- Se hai più PC in casa, dovranno scaricare gli aggiornamenti singolarmente invece di passarseli tra loro.
"@
    APPLY_BINGSEARCH_TWEAK        = Show-MenuChoice -Question "Disattivare Bing Search e suggerimenti web nel menu Start?" -DefaultChoice $true -Details @"
PRO:
- Rende la ricerca nel menu Start piu' veloce e focalizzata solo sui file locali.
- Aumenta la privacy evitando di inviare le tue ricerche a Microsoft.
- Pulisce l'interfaccia di ricerca da risultati web non richiesti.
CONTRO:
- Perdi la comoda funzionalita' di cercare sul web direttamente dal menu Start.
"@
    APPLY_SUGGESTED_APPS_TWEAK    = Show-MenuChoice -Question "Disattivare app suggerite, annunci e contenuti sponsorizzati?" -DefaultChoice $true -Details @"
PRO:
- Rimuove annunci, app suggerite e 'consigli' dal menu Start e da altre aree di Windows.
- Offre un'esperienza utente piu' pulita e meno invasiva.
CONTRO:
- Potresti non vedere alcuni suggerimenti di app o funzionalita' di Microsoft (molto raro).
"@
    APPLY_DISABLE_GAMEBAR         = Show-MenuChoice -Question "Disattivare COMPLETAMENTE la Game Bar e DVR?" -DefaultChoice $false -Details @"
PRO:
- Libera risorse se non registri clip di gioco.
CONTRO:
- [ATTENZIONE] Rompe le funzionalita' Xbox, l'invito agli amici nei giochi e la registrazione clip.
- Se usi il controller Xbox o giochi cross-platform, rispondi NO.
"@
    APPLY_DISABLE_LOCKSCREEN_BLUR = Show-MenuChoice -Question "Disattivare l'effetto sfocatura sulla schermata di blocco?" -DefaultChoice $true -Details @"
PRO:
- Rende l'immagine di sfondo della schermata di login perfettamente nitida.
- Puo' rendere la comparsa della schermata di login leggermente piu' veloce su PC datati.
CONTRO:
- Modifica puramente estetica, si perde l'effetto 'acrilico' di Windows.
"@
    APPLY_TASKBAR_SECONDS         = Show-MenuChoice -Question "Mostrare i secondi nell'orologio della barra delle applicazioni?" -DefaultChoice $true -Details @"
PRO:
- Permette di visualizzare l'ora con precisione al secondo, utile in molti contesti.
CONTRO:
- Causa un consumo di CPU leggermente superiore (impatto quasi nullo su PC moderni).
"@
	APPLY_DISABLE_STICKYKEYS      = Show-MenuChoice -Question "Disattivare scorciatoia 'Tasti Permanenti' (5 volte Shift)?" -DefaultChoice $true -Details @"
PRO:
- Evita che premendo 5 volte SHIFT (comune nei giochi FPS) appaia la finestra di dialogo che interrompe il gioco.
CONTRO:
- Rende più difficile l'attivazione delle funzioni di accessibilità per chi ne ha bisogno.
"@
    APPLY_DISABLE_AI              = Show-MenuChoice -Question "Disattivare le funzionalita' AI (Copilot, Recall, etc.)?" -DefaultChoice $true -Details @"
PRO:
- Puoi scegliere le singole funzioni da disattivare (Copilot, Recall, Click to Do, agente Impostazioni, AI di Paint).
- Disinstalla l'app Copilot se presente con metodo Microsoft standard e usa solo policy ufficiali Microsoft.
- Nessuno script esterno e nessun file di sistema cancellato a mano: non fa scattare Bitdefender e non tocca Windows Update.
CONTRO:
- Perdi le funzioni che scegli di disattivare (Copilot, Recall, Azioni con un clic, agente AI Impostazioni o AI in Paint).
"@
APPLY_RAM_SCHEDULER           = Show-MenuChoice -Question "Installare 'RAM Cleaner' automatico (Task Pianificato)?" -DefaultChoice $true -Details @"
PRO:
- Crea uno script che svuota la 'Working Set' della RAM ogni 5 minuti.
- Mantiene il sistema reattivo liberando memoria da app pesanti (Discord, Spotify, Browser).
- Funziona in background in modo invisibile.
CONTRO:
- Aggiunge un task pianificato al sistema.
"@
    APPLY_MULTITASKING_TWEAK      = Show-MenuChoice -Question "Ottimizzare il Multitasking (Snap Assist, Alt+Tab, Focus)?" -DefaultChoice $true -Details @"
PRO:
- Disabilita i suggerimenti fastidiosi quando sposti le finestre (Snap Assist).
- Alt+Tab mostra SOLO le finestre aperte (niente schede Edge).
- Impedisce alle app in background di rubare il focus mentre scrivi o giochi.
CONTRO:
- Perdi le funzionalita' di layout finestre 'intelligente' di Windows 11.
"@
    APPLY_KERNEL_TWEAKS           = Show-MenuChoice -Question "Applicare ottimizzazioni Kernel avanzate (Timer)?" -DefaultChoice $true -Details @"
PRO:
- Modifiche di basso livello che possono migliorare la reattivita' generale del sistema.
- Ottimizza la sincronizzazione dei timer della CPU (TSC).
CONTRO:
- Essendo modifiche al cuore del sistema, c'e' un rischio (basso) di instabilita' su hardware particolari.
"@
    APPLY_DISABLE_PRINTER         = Show-MenuChoice -Question "Disabilitare il servizio di stampa (Spooler)?" -DefaultChoice $true -Details @"
PRO:
- Libera una piccola quantita' di RAM e risorse CPU se non si usa mai una stampante.
- Chiude potenziali vulnerabilita' di sicurezza legate al servizio Spooler.
CONTRO:
- Impossibile stampare o usare stampanti PDF finche' il servizio non viene riattivato.
"@
    APPLY_DESKTOP_ICONS           = Show-MenuChoice -Question "Mostrare le icone classiche (Questo PC, Rete) sul desktop?" -DefaultChoice $false -Details @"
PRO:
- Aggiunge collegamenti rapidi a 'Questo PC', 'Rete' e 'Pannello di Controllo' sul desktop.
CONTRO:
- Aggiunge piu' icone sul desktop, che alcuni utenti preferiscono mantenere pulito.
"@
}

# --- Tweak Piano Energetico ---
$isLaptop = (Get-CimInstance -ClassName Win32_SystemEnclosure).ChassisTypes | Where-Object { $_ -in 8, 9, 10, 14 }
if ($isLaptop) {
    $Tweaks.APPLY_ULTIMATE_PERF = Show-MenuChoice -Question "Attivare piano 'Prestazioni Eccellenti' (IMPATTO BATTERIA)?" -DefaultChoice $false -Details @"
PRO:
- E' il piano energetico piu' aggressivo, elimina ogni micro-latenza legata al risparmio energetico della CPU.
- Ideale per gaming competitivo, produzione audio/video e workstation.
CONTRO:
- Aumenta il consumo energetico e il calore prodotto. Su un portatile, riduce drasticamente la durata della batteria.
"@
}
else {
    $Tweaks.APPLY_ULTIMATE_PERF = Show-MenuChoice -Question "Attivare piano energetico 'Prestazioni Eccellenti'?" -DefaultChoice $true -Details @"
PRO:
- E' il piano energetico piu' aggressivo, elimina ogni micro-latenza legata al risparmio energetico della CPU.
- Ideale per gaming competitivo, produzione audio/video e workstation.
CONTRO:
- Aumenta il consumo energetico e il calore prodotto.
"@
}

# --- Tweak Specifici per CPU ---
$cpu = Get-CimInstance Win32_Processor
$cpuManufacturer = $cpu.Manufacturer.Trim()

if ($cpuManufacturer -eq "GenuineIntel") {
    $Tweaks.APPLY_INTEL_TSX_TWEAK = Show-MenuChoice -Question "[CPU INTEL] Disabilitare TSX per sicurezza/stabilita' (avanzato)?" -DefaultChoice $false -Details @"
PRO:
- Aumenta la sicurezza chiudendo una potenziale via per vulnerabilita' hardware.
- Puo' migliorare la stabilita' in alcuni giochi o applicazioni.
CONTRO:
- Si perde un potenziale (spesso minimo) aumento di prestazioni in carichi di lavoro specifici.
"@
    $Tweaks.APPLY_INTEL_BOOST_TWEAK = Show-MenuChoice -Question "[CPU INTEL] Ottimizzare modalita' boost CPU (Aggressiva)?" -DefaultChoice $false -Details @"
PRO:
- Imposta la gestione della frequenza su 'Aggressiva', migliorando la reattivita'.
CONTRO:
- Puo' aumentare leggermente consumi e temperature.
"@
}

if ($cpuManufacturer -eq "AuthenticAMD") {
    $Tweaks.APPLY_AMD_HPET_TWEAK = Show-MenuChoice -Question "[CPU AMD] Disabilitare HPET per ridurre latenza (avanzato)?" -DefaultChoice $false -Details @"
PRO:
- Forza l'uso del timer TSC della CPU, piu' veloce e preciso su architetture Ryzen.
- Puo' ridurre la latenza in giochi e applicazioni sensibili al tempo.
CONTRO:
- Su alcuni rari sistemi potrebbe causare problemi di sincronizzazione o instabilita'.
"@
    $Tweaks.APPLY_AMD_CORE_PARKING_TWEAK = Show-MenuChoice -Question "[CPU AMD] Disabilitare Core Parking (mantiene tutti i core attivi)?" -DefaultChoice $false -Details @"
PRO:
- Mantiene tutti i core della CPU sempre attivi e pronti, riducendo micro-latenze.
CONTRO:
- Aumenta il consumo energetico e le temperature a riposo (idle).
"@
}

# --- Tweak PC Datato ---
$totalRamGB = [Math]::Truncate((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
if ($totalRamGB -le 4) {
    $Tweaks.APPLY_UNLOADDLL_TWEAK = Show-MenuChoice -Question "[PC DATATO] Forzare unload delle DLL per liberare RAM (rischioso)?" -DefaultChoice $false -Details @"
PRO:
- Forza Windows a rimuovere dalla RAM le librerie (.DLL) non appena un programma viene chiuso, liberando memoria.
CONTRO:
- [RISCHIOSO] Puo' causare rallentamenti (se le DLL devono essere ricaricate spesso) e instabilita' del sistema.
- Generalmente sconsigliato sui sistemi moderni.
"@
}

if ($isWin11) {
    Write-Host "`n--- Opzioni Specifiche Windows 11 ---" -ForegroundColor Cyan

    $Tweaks.APPLY_CLASSIC_CONTEXT_MENU    = Show-MenuChoice -Question "Ripristinare il menu contestuale classico di Windows 10?" -DefaultChoice $true -Details @"
PRO:
- Mostra immediatamente tutte le opzioni disponibili, senza il passaggio 'Mostra altre opzioni'.
- Migliora notevolmente la velocita' di lavoro per gli utenti esperti.
CONTRO:
- Perdi il nuovo menu contestuale di Windows 11, piu' minimale ma meno funzionale.
"@

    $Tweaks.APPLY_CLASSIC_RIBBON          = Show-MenuChoice -Question "Attivare l'interfaccia 'ribbon' classica in Esplora File?" -DefaultChoice $true -Details @"
PRO:
- Ripristina la barra multifunzione completa e ricca di funzionalita' di Windows 10.
- Offre accesso diretto a molti piu' comandi rispetto alla nuova barra semplificata.
CONTRO:
- Perdi la nuova barra dei comandi di Windows 11, piu' pulita ma con meno opzioni visibili.
"@
    $Tweaks.APPLY_BLOCK_EDGE_CHAT         = Show-MenuChoice -Question "Bloccare la reinstallazione automatica di Edge e Chat?" -DefaultChoice $true -Details @"
PRO:
- Impedisce a Windows Update di reinstallare forzatamente Microsoft Edge o l'app Chat.
- Utile se si preferisce usare browser o app di messaggistica alternativi.
CONTRO:
- Nessuno, se non si utilizzano questi specifici programmi Microsoft.
"@
    $Tweaks.APPLY_BYPASS_CHECKS           = Show-MenuChoice -Question "Applicare Bypass dei requisiti di sistema (TPM, Secure Boot)?" -DefaultChoice $true -Details @"
PRO:
- Permette di installare o aggiornare Windows 11 su hardware non ufficialmente supportato.
CONTRO:
- Microsoft potrebbe in futuro negare aggiornamenti a sistemi non conformi.
- Si disattivano controlli pensati per migliorare la sicurezza del sistema.
"@
}  # end $Tweaks interactive block

    # --- Tweak Aggiunti (da da_aggiungere) - Menu Interattivo ---
    $Tweaks.APPLY_DISABLE_INDEXING_TWEAK = Show-MenuChoice -Question "Disabilitare il servizio di indicizzazione Windows Search?" -DefaultChoice $true -Details @"
PRO:
- La ricerca funziona ancora, ma senza risultati indicizzati (piu' lenta ma senza I/O background in continuo).
CONTRO:
- Ricerca file piu' lenta, specialmente su grandi quantita' di dati.
"@

    $Tweaks.APPLY_DISABLE_USB_STANDBY_TWEAK = Show-MenuChoice -Question "Disabilitare USB Selective Suspend (nessuna sospensione porte USB)?" -DefaultChoice $true -Details @"
PRO:
- Impedisce a Windows di sospendere singole porte USB per risparmiare energia.
- Utile per DAC audio, controller, tastiere meccaniche e hub USB.
CONTRO:
- Leggero aumento dei consumi su portatili in batteria.
"@

    $Tweaks.APPLY_FORCE_S3_SLEEP_TWEAK = Show-MenuChoice -Question "Forzare sleep S3 tradizionale invece di Modern Standby (S0ix)?" -DefaultChoice $false -Details @"
PRO:
- Torna al sleep S3 tradizionale, piu' stabile e compatibile su alcuni hardware.
CONTRO:
- Funziona solo se il firmware/UEFI supporta S3. Su PC moderni puo' essere ignorato dal BIOS.
"@

    $Tweaks.APPLY_HIDE_ONEDRIVE_TWEAK = Show-MenuChoice -Question "Nascondere OneDrive dalla barra laterale di Esplora File?" -DefaultChoice $false -Details @"
PRO:
- Rimuove OneDrive da Esplora File e Questo PC senza disinstallarlo.
- I file restano accessibili da %USERPROFILE%\OneDrive.
CONTRO:
- OneDrive deve essere raggiunto manualmente tramite il percorso della cartella.
"@

    $Tweaks.APPLY_DISABLE_ANIMATIONS_TWEAK = Show-MenuChoice -Question "Disabilitare animazioni visive non essenziali?" -DefaultChoice $true -Details @"
PRO:
- Disabilita fade/slide menu, animazioni minimize/maximize e altre animazioni non essenziali.
- Migliora la reattivita' percepita, specialmente su PC datati.
CONTRO:
- Interfaccia meno fluida esteticamente.
"@

    if ($Tweaks.APPLY_DISABLE_AI -and -not $PSBoundParameters.ContainsKey('AiOptions')) {
        Write-Host "`n--- Sotto-opzioni AI ---" -ForegroundColor Cyan
        Write-Host "  1) Copilot e rimozione app Microsoft.Copilot"
        Write-Host "  2) Recall / Richiamo (snapshot e rimozione componente)"
        Write-Host "  3) Azioni con un clic (Click to Do)"
        Write-Host "  4) Agente AI nelle Impostazioni"
        Write-Host "  5) Funzioni AI in Paint (Image Creator, Cocreator, Riempimento)"
        $aiMap = @{ '1' = 'COPILOT'; '2' = 'RECALL'; '3' = 'CLICKTODO'; '4' = 'SETTINGS_AI'; '5' = 'PAINT_AI' }
        $aiPick = Read-Host "Quali disattivare? Numeri separati da virgola (Invio = tutte)"
        if ($aiPick -and $aiPick.Trim() -ne '') {
            $picked = @($aiPick -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $aiMap.ContainsKey($_) } | ForEach-Object { $aiMap[$_] } | Select-Object -Unique)
            if ($picked.Count -gt 0) {
                $AiOptions = $picked
                Write-Host "  -> Opzioni AI scelte: $($AiOptions -join ', ')" -ForegroundColor Green
            } else {
                Write-Warning "Nessun numero valido (1-5) riconosciuto: verranno applicate tutte le opzioni AI."
            }
        }
    }
}  # end if (-not $Silent)

# ===================================================================
# === COSTRUZIONE TWEAKS IN MODO SILENZIOSO (per Hub) ===
# In modalita' -Silent, $Tweaks e' gia' vuoto — lo popola dai param. ===
# ===================================================================
if ($Silent) {
    Write-Host "[*] Modalita' silenziosa: applicazione tweak selezionati..." -ForegroundColor Cyan
    $Tweaks = @{}

    # Tutti i tweak partono da $false; si attivano SOLO gli ID richiesti da ApplyOnly
    $defaultTweaks = @{
        APPLY_WINUPDATE_TWEAK         = $false
        APPLY_DISABLE_WUDO            = $false
        APPLY_BINGSEARCH_TWEAK        = $false
        APPLY_SUGGESTED_APPS_TWEAK    = $false
        APPLY_DISABLE_GAMEBAR         = $false
        APPLY_DISABLE_LOCKSCREEN_BLUR = $false
        APPLY_TASKBAR_SECONDS         = $false
        APPLY_DISABLE_STICKYKEYS      = $false
        APPLY_DISABLE_AI              = $false
        APPLY_RAM_SCHEDULER           = $false
        APPLY_MULTITASKING_TWEAK      = $false
        APPLY_KERNEL_TWEAKS           = $false
        APPLY_DISABLE_PRINTER         = $false
        APPLY_DESKTOP_ICONS           = $false
        APPLY_ULTIMATE_PERF           = $false
        APPLY_INTEL_TSX_TWEAK         = $false
        APPLY_INTEL_BOOST_TWEAK       = $false
        APPLY_AMD_HPET_TWEAK          = $false
        APPLY_AMD_CORE_PARKING_TWEAK  = $false
        APPLY_UNLOADDLL_TWEAK         = $false
        APPLY_CLASSIC_CONTEXT_MENU    = $false
        APPLY_CLASSIC_RIBBON          = $false
        APPLY_BLOCK_EDGE_CHAT         = $false
        APPLY_BYPASS_CHECKS           = $false
        APPLY_DISABLE_INDEXING_TWEAK  = $false
        APPLY_DISABLE_USB_STANDBY_TWEAK = $false
        APPLY_FORCE_S3_SLEEP_TWEAK    = $false
        APPLY_HIDE_ONEDRIVE_TWEAK     = $false
        APPLY_DISABLE_ANIMATIONS_TWEAK = $false
    }

    if ($ApplyOnly.Count -gt 0) {
        foreach ($id in $ApplyOnly) {
            $idUpper = $id.ToUpper().Trim()
            if ($IdToTweakKey.ContainsKey($idUpper)) {
                $defaultTweaks[$IdToTweakKey[$idUpper]] = $true
            } else {
                Write-Warning "ID tweak non riconosciuto: $id"
            }
        }
    } else {
        # -Silent senza -ApplyOnly (launcher noGUI "tutti i tweak in silenzio"): attiva tutti i tweak mappati
        foreach ($key in @($defaultTweaks.Keys)) { $defaultTweaks[$key] = $true }
    }

    foreach ($key in $defaultTweaks.Keys) {
        $Tweaks[$key] = $defaultTweaks[$key]
    }

    $appliedListText = if ($ApplyOnly.Count -gt 0) { $ApplyOnly -join ', ' } else { "TUTTI ($($defaultTweaks.Count) tweak)" }
    Write-Host "[*] Tweak da applicare: $appliedListText" -ForegroundColor Yellow
    if ($ApplyOnly.Count -gt 0 -and $ApplyOnly -contains 'AI') {
        Write-Host "[*] Sotto-opzioni AI richieste: $(if ($AiOptions.Count -gt 0) { $AiOptions -join ', ' } else { 'TUTTE (default)' })" -ForegroundColor Cyan
    }
}

if (-not $Silent) { Clear-Host }

# ===================================================================
# === FUNZIONI HELPER PER APPLICARE TWEAK ===
# ===================================================================
# Funzione per creare la chiave di registro se non esiste
function New-RegistryKey {
    param(
        [string]$Path
    )
    if (-not (Test-Path -Path $Path)) {
        New-Item -Path $Path -Force -ErrorAction SilentlyContinue | Out-Null
    }
}

# Funzione per impostare una proprietà del registro
function Set-RegValue {
    param(
        [string]$Path,
        [string]$Name,
        $Value,
        [string]$Type = "DWord"
    )
    try {
        New-RegistryKey -Path $Path
        # Se il nome è vuoto o (Default), imposta il valore predefinito della chiave
        if ([string]::IsNullOrEmpty($Name) -or $Name -eq "(Default)") {
            Set-Item -Path $Path -Value $Value -Force -ErrorAction Stop
        } else {
            Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type $Type -Force -ErrorAction Stop
        }
    }
    catch {
        Write-Warning "Impossibile impostare il valore di registro: $Path -> $Name"
    }
}

# Funzione per gestire i servizi
function Set-ServiceState {
    param(
        [string]$Name,
        [string]$StartupType = "Disabled",
        [bool]$StopService = $true
    )
    try {
        $service = Get-Service -Name $Name -ErrorAction SilentlyContinue
        if ($service) {
            Set-Service -Name $Name -StartupType $StartupType -ErrorAction Stop
            if ($StopService) {
                Stop-Service -Name $Name -Force -ErrorAction SilentlyContinue
            }
        }
    }
    catch {
        Write-Warning "Impossibile configurare il servizio: $Name"
    }
}

# ===================================================================
# === INIZIO ESECUZIONE SCRIPT ===
# ===================================================================

# --- Controllo Esecuzione Precedente ---
$completionFile = "$PSScriptRoot\REG_OPTIMIZER_COMPLETED"
if (-not $Silent -and (Test-Path $completionFile)) {
    Write-Warning "Questo script di ottimizzazione e' gia' stato eseguito."
    $continue = Read-Host "Vuoi continuare comunque? (S/N)"
    if ($continue -ne 'S') {
        Write-Host "Uscita dallo script."
        Start-Sleep -Seconds 3
        exit
    }
}

# --- Punto di Ripristino ---
Write-Host "[*] Attivazione e configurazione del Ripristino di Sistema..." -ForegroundColor Yellow
try {
    Enable-ComputerRestore -Drive "C:\"
    vssadmin resize shadowstorage /on=c: /for=c: /maxsize=10% > $null 2>&1
}
catch {
    Write-Warning "Impossibile configurare il ripristino di sistema."
}

Write-ProgressMessage "Creazione punto di ripristino 'Pre_Ottimizzazione_Registro'..."
Write-Host "[*] Creazione punto di ripristino 'Pre_Ottimizzazione_Registro'..." -ForegroundColor Yellow
Checkpoint-Computer -Description "Pre_Ottimizzazione_Registro" -RestorePointType "MODIFY_SETTINGS"

# ===================================================================
# === APPLICAZIONE TWEAK ===
# ===================================================================
Write-Host "`n[*] Inizio applicazione delle ottimizzazioni selezionate..." -ForegroundColor Green

# --- Privacy e Telemetria ---
if ($Tweaks.APPLY_WINUPDATE_TWEAK) {
    Write-Host "  -> Configurazione Windows Update: SOLO Sicurezza e Defender (Niente Driver)..."
    Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" "ExcludeWUDriversInQualityUpdate" 1
	Remove-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -Name "NoAutoUpdate" -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -Name "AUOptions" -ErrorAction SilentlyContinue
    Write-ProgressMessage "Configurazione Windows Update."
}

Write-Host "  -> Disattivazione della telemetria e raccolta dati..."
Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection" "AllowTelemetry" 0
Set-RegValue "HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Policies\DataCollection" "AllowTelemetry" 0
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection" "AllowTelemetry" 0
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\PreviewBuilds" "AllowBuildPreview" 0
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\CurrentVersion\Software Protection Platform" "NoGenTicket" 1
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\SQMClient\Windows" "CEIPEnable" 0
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppCompat" "AITEnable" 0
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\TabletPC" "PreventHandwritingDataSharing" 1
Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\TextInput" "AllowLinguisticDataCollection" 0

Get-ScheduledTask -TaskPath "\Microsoft\Windows\Application Experience\" -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -in "Microsoft Compatibility Appraiser", "ProgramDataUpdater" } | Disable-ScheduledTask -ErrorAction SilentlyContinue
Get-ScheduledTask -TaskPath "\Microsoft\Windows\Autochk\" -TaskName "Proxy" -ErrorAction SilentlyContinue | Disable-ScheduledTask -ErrorAction SilentlyContinue
Get-ScheduledTask -TaskPath "\Microsoft\Windows\Customer Experience Improvement Program\" -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -in "Consolidator", "UsbCeip" } | Disable-ScheduledTask -ErrorAction SilentlyContinue
Get-ScheduledTask -TaskPath "\Microsoft\Windows\Customer Experience Improvement Program\" -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -in "BthServ" } | Disable-ScheduledTask -ErrorAction SilentlyContinue # Aggiunto da Reg.bat
Get-ScheduledTask -TaskPath "\Microsoft\Windows\DiskDiagnostic\" -TaskName "Microsoft-Windows-DiskDiagnosticDataCollector" -ErrorAction SilentlyContinue | Disable-ScheduledTask -ErrorAction SilentlyContinue
Write-ProgressMessage "Disattivazione Telemetria e Raccolta Dati."

# --- Ottimizzazioni Menu Start ed Esplora File ---
if ($Tweaks.APPLY_BINGSEARCH_TWEAK) {
    Write-Host "  -> Disattivazione di Bing Search e suggerimenti web nel menu Start..."
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Search" "BingSearchEnabled" 0
    Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search" "DisableWebSearch" 1
    Set-RegValue "HKCU:\Software\Policies\Microsoft\Windows\Explorer" "DisableSearchBoxSuggestions" 1
    Write-ProgressMessage "Disattivazione Bing Search."
}

Write-Host "  -> Disattivazione Highlights di ricerca nel menu Start..."
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search" "EnableDynamicContentInWSB" 0

if ($Tweaks.APPLY_SUGGESTED_APPS_TWEAK) {
    Write-Host "  -> Disattivazione delle app suggerite, annunci e contenuti sponsorizzati..."
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "ContentDeliveryAllowed" 0
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContentEnabled" 0
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "OemPreInstalledAppsEnabled" 0
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "PreInstalledAppsEnabled" 0
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "PreInstalledAppsEverEnabled" 0
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SilentInstalledAppsEnabled" 0
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SystemPaneSuggestionsEnabled" 0
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-310093Enabled" 0 # Aggiunto da Reg.bat
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-314559Enabled" 0 # Aggiunto da Reg.bat
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-314563Enabled" 0
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-338387Enabled" 0 # Aggiunto da Reg.bat
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-338388Enabled" 0 # Aggiunto da Reg.bat
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-338389Enabled" 0 # Aggiunto da Reg.bat
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-338393Enabled" 0 # Aggiunto da Reg.bat
    Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent" "DisableWindowsConsumerFeatures" 1
    Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent" "DisableThirdPartySuggestions" 1
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "RotatingLockScreenOverlayEnabled" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SoftLandingEnabled" 0
    Set-RegValue "HKCU:\Software\Policies\Microsoft\Windows\CloudContent" "DisableThirdPartySuggestions" 1
    Set-RegValue "HKCU:\Software\Policies\Microsoft\Windows\CloudContent" "DisableTailoredExperiencesWithDiagnosticData" 1
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "ShowSyncProviderNotifications" 0
    Write-ProgressMessage "Disattivazione app suggerite e annunci."
	# Disabilita ID Pubblicità
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo" "Enabled" 0
    # Impedisce ai siti di vedere la lista lingue
    Set-RegValue "HKCU:\Control Panel\International\User Profile" "HttpAcceptLanguageOptOut" 1
    # Disabilita tracking avvio app (migliora Start)
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "Start_TrackProgs" 0
    # Disabilita suggerimenti Impostazioni extra
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-353694Enabled" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-353696Enabled" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-353698Enabled" 0
    
    # Disabilita Geolocalizzazione (Opzionale ma richiesto dal file reg)
    Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location" "Value" "Deny" "String"
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location" "Value" "Deny" "String"
    
    Write-ProgressMessage "Privacy e No-Ads applicati."
    # Aggiunte altre chiavi per una pulizia più approfondita, equivalenti a quelle nel file .bat
}

Write-Host "  -> Disattivazione schermata 'Completiamo la configurazione del tuo dispositivo' (OOBE)..."
Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\UserProfileEngagement" "ScoobeSystemSettingEnabled" 0

Write-Host "  -> Disattivazione del servizio 'Connected User Experiences and Telemetry'..."
Set-ServiceState "DiagTrack" "Disabled"

Write-Host "  -> Attivazione visualizzazione estensioni per i tipi di file conosciuti..."
Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "HideFileExt" 0

if ($Tweaks.APPLY_CLASSIC_CONTEXT_MENU) {
    Write-Host "  -> Ripristino del menu contestuale classico di Windows 10..."
    Set-RegValue "HKCU:\SOFTWARE\CLASSES\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32" "" "" "String"
    Write-ProgressMessage "Ripristino menu contestuale classico."
}

if ($Tweaks.APPLY_CLASSIC_RIBBON) {
    Write-Host "  -> Ripristino dell'interfaccia 'ribbon' classica in Esplora File..."
    Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked" "{e2bf9676-5f8f-435c-97eb-11607a5bedf7}" "" "String"
}

if ($Tweaks.APPLY_DESKTOP_ICONS) {
    Write-Host "  -> Visualizzazione delle icone classiche sul desktop..."
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel" "{20D04FE0-3AEA-1069-A2D8-08002B30309D}" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel" "{59031a47-3f72-44a7-89c5-5595fe6b30ee}" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel" "{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel" "{645FF040-5081-101B-9F08-00AA002F954E}" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel" "{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}" 0
    # Le chiavi per ClassicStartMenu sono ridondanti su Win10/11 ma incluse per completezza
    Get-ChildItem "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\ClassicStartMenu" -ErrorAction SilentlyContinue | Set-ItemProperty -Name "{20D04FE0-3AEA-1069-A2D8-08002B30309D}" -Value 0 -ErrorAction SilentlyContinue
}

Write-Host "  -> Impostazione di Esplora File per aprirsi su 'Questo PC'..."
Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "LaunchTo" 1

Write-Host "  -> Rimozione dell'icona Chat (Microsoft Teams) dalla barra delle applicazioni..."
Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "TaskbarMn" 0
Write-ProgressMessage "Ottimizzazioni Menu Start ed Esplora File."

# --- Ottimizzazioni Interfaccia e Usabilità ---
Write-Host "  -> Attivazione cronologia appunti (Win+V) con sincronizzazione manuale..."
Set-RegValue "HKCU:\Software\Microsoft\Clipboard" "EnableClipboardHistory" 1
Set-RegValue "HKCU:\Software\Microsoft\Clipboard" "CloudClipboardAutomaticUpload" 0
Set-RegValue "HKCU:\Software\Microsoft\Clipboard" "EnableCloudClipboard" 1

if ($Tweaks.APPLY_DISABLE_LOCKSCREEN_BLUR) {
    Write-Host "  -> Disattivazione dell'effetto sfocatura sulla schermata di blocco..."
    Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" "DisableAcrylicBackgroundOnLogon" 1
}
Write-Host "  -> Disattivazione delle domande di sicurezza per gli account locali..." # Aggiunto da Reg.bat
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" "NoLocalPasswordResetQuestions" 1 # Aggiunto da Reg.bat

Write-Host "  -> Disattivazione dei Widget (Notizie e interessi)..."
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Dsh" "AllowNewsAndInterests" 0

Write-Host "  -> Impostazione del layout del menu Start per mostrare piu' elementi ancorati..." # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "Start_Layout" 1 # Aggiunto da Reg.bat

Write-Host "  -> Mostra le app piu' usate nel menu Start..." # Aggiunto da Reg.bat
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer" "ShowOrHideMostUsedApps" 1 # Aggiunto da Reg.bat



Write-Host "  -> Disattivazione del messaggio 'Requisiti di sistema non supportati' (watermark)..."
Set-RegValue "HKCU:\Control Panel\UnsupportedHardwareNotificationCache" "SV1" 0
Set-RegValue "HKCU:\Control Panel\UnsupportedHardwareNotificationCache" "SV2" 0

Write-Host "  -> Disattivazione effetti visivi non essenziali per massime prestazioni..."
Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" "EnableTransparency" 0
Set-RegValue "HKCU:\Software\Microsoft\Windows\DWM" "EnableAeroPeek" 0
Set-RegValue "HKCU:\Software\Microsoft\Windows\DWM" "EnableBlurBehind" 0
Set-RegValue "HKCU:\Control Panel\Desktop" "FontSmoothing" "2" "String"
Set-RegValue "HKCU:\Control Panel\Desktop" "DragFullWindows" "1" "String"

Write-ProgressMessage "Ottimizzazioni Interfaccia e Usabilità."
# --- Ottimizzazioni Gaming e Prestazioni ---
if ($Tweaks.APPLY_DISABLE_GAMEBAR) {
Write-Host "  -> Disattivazione di Game Bar, Game DVR e Ottimizzazioni Schermo Intero..."
Set-RegValue "HKCU:\Software\Microsoft\GameBar" "AllowAutoGameMode" 0
Set-RegValue "HKCU:\Software\Microsoft\GameBar" "AutoGameModeEnabled" 0
Set-RegValue "HKLM:\SOFTWARE\Microsoft\PolicyManager\default\ApplicationManagement\AllowGameDVR" "value" 0
Set-RegValue "HKCU:\System\GameConfigStore" "GameDVR_Enabled" 0
Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR" "AppCaptureEnabled" 0
Set-RegValue "HKCU:\System\GameConfigStore" "GameDVR_FSEBehavior" 2
Set-RegValue "HKCU:\System\GameConfigStore" "GameDVR_FSEBehaviorMode" 2
Set-RegValue "HKCU:\System\GameConfigStore" "GameDVR_DXGIHonorFSEWindowsCompatible" 1
Set-RegValue "HKCU:\System\GameConfigStore" "GameDVR_HonorUserFSEBehaviorMode" 1
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR" "AllowGameDVR" 0
Write-Host "  -> Assegnazione protocolli ms-gamebar a systray per evitare popup 'Come vuoi aprire...'..."
$fixProtocols = @("ms-gamebar", "ms-gamebarservices", "ms-gamingoverlay")
foreach ($p in $fixProtocols) {
    $path = "Registry::HKEY_CLASSES_ROOT\$p"
    if (!(Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
    Set-ItemProperty -Path $path -Name "(Default)" -Value "URL:$p"
    Set-ItemProperty -Path $path -Name "URL Protocol" -Value ""
    Set-ItemProperty -Path $path -Name "NoOpenWith" -Value ""
    $cmdPath = "$path\shell\open\command"
    if (!(Test-Path $cmdPath)) { New-Item -Path $cmdPath -Force | Out-Null }
    Set-ItemProperty -Path $cmdPath -Name "(Default)" -Value "$env:SystemRoot\System32\systray.exe"
}
} 
else {
    Write-Host "  -> Game Bar MANTENUTA attiva (come richiesto)." -ForegroundColor Cyan
}

if ($Tweaks.APPLY_DISABLE_STICKYKEYS) {
    Write-Host "  -> Disattivazione scorciatoia Tasti Permanenti (No more 5x Shift)..."
    # Imposta i flag per disabilitare la richiesta (StickyKeys, ToggleKeys, FilterKeys)
    Set-RegValue "HKCU:\Control Panel\Accessibility\StickyKeys" "Flags" "506" "String"
    Set-RegValue "HKCU:\Control Panel\Accessibility\ToggleKeys" "Flags" "58" "String"
    Set-RegValue "HKCU:\Control Panel\Accessibility\Keyboard Response" "Flags" "122" "String"
}

Write-Host "  -> Prioritizzazione GPU per i giochi..."
Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games" "GPU Priority" 8
Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games" "Scheduling Category" "High" "String"
Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games" "SFIO Priority" "High" "String"

Write-Host "  -> Disattivazione della Manutenzione Automatica..."
Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\Maintenance" "MaintenanceDisabled" 1

Write-Host "  -> Disattivazione del Power Throttling..."
Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling" "PowerThrottlingOff" 1

Write-Host "  -> Ottimizzazione dei timeout per migliorare la reattivita' e la velocita' di spegnimento..."
Set-RegValue "HKCU:\Control Panel\Desktop" "AutoEndTasks" 0
#Set-RegValue "HKCU:\Control Panel\Desktop" "HungAppTimeout" 2000
Set-RegValue "HKCU:\Control Panel\Desktop" "MenuShowDelay" 120
Set-RegValue "HKCU:\Control Panel\Desktop" "WaitToKillAppTimeout" 10000
#Set-RegValue "HKCU:\Control Panel\Desktop" "LowLevelHooksTimeout" 2000
Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control" "WaitToKillServiceTimeout" 10000
# Write-Host "  -> Ripristino dei timeout predefiniti di Windows (Rimozione ottimizzazioni)..."
# Rimuove il valore LowLevelHooksTimeout se esiste
Remove-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name "LowLevelHooksTimeout" -ErrorAction SilentlyContinue
# Rimuove il valore HungAppTimeout se esiste
Remove-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name "HungAppTimeout" -ErrorAction SilentlyContinue

Write-Host "  -> Disattivazione notifiche fantasma..."
Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "TaskbarBadges" 0
Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "EnableBalloonTips" 0
Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications" "ToastEnabled" 0

Write-Host "  -> Disattivazione del servizio NDU (potenziale memory leak)..."
Set-RegValue "HKLM:\SYSTEM\ControlSet001\Services\Ndu" "Start" 4

Write-Host "  -> Disattivazione della 'Large System Cache'..."
Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" "LargeSystemCache" 0

Write-Host "  -> Aggiunta opzioni 'Copia in...' e 'Sposta in...' al menu contestuale..."
Set-RegValue "HKLM:\SOFTWARE\Classes\AllFilesystemObjects\shellex\ContextMenuHandlers\Copy To" "" "{C2FBB630-2971-11D1-A18C-00C04FD75D13}" "String"
Set-RegValue "HKLM:\SOFTWARE\Classes\AllFilesystemObjects\shellex\ContextMenuHandlers\Move To" "" "{C2FBB631-2971-11D1-A18C-00C04FD75D13}" "String"
Write-ProgressMessage "Ottimizzazioni Gaming e Prestazioni."

# --- Ottimizzazioni Varie ---
Write-Host "  -> Disattivazione completa di Cortana..."
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search" "AllowCortana" 0

Write-Host "  -> Disattivazione della telemetria di Microsoft Office..." # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedapplications" "accesssolution" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedapplications" "olksolution" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedapplications" "onenotesolution" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedapplications" "pptsolution" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedapplications" "projectsolution" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedapplications" "publishersolution" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedapplications" "visiosolution" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedapplications" "wdsolution" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedapplications" "xlsolution" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedsolutiontypes" "agave" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedsolutiontypes" "appaddins" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedsolutiontypes" "comaddins" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedsolutiontypes" "documentfiles" 1 # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Policies\microsoft\office\16.0\osm\preventedsolutiontypes" "templatefiles" 1 # Aggiunto da Reg.bat

Write-Host "  -> Rimozione del ritardo all'avvio dei programmi (Startup Delay)..." # Aggiunto da Reg.bat
Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize" "StartupDelayInMSec" 0 # Aggiunto da Reg.bat

Write-Host "  -> Disattivazione del tracciamento delle app per migliorare le prestazioni di Start/Ricerca..."
Set-RegValue "HKCU:\Software\Policies\Microsoft\Windows\EdgeUI" "DisableMFUTracking" 1

Write-Host "  -> Disattivazione di Windows Error Reporting..."
Set-RegValue "HKCU:\Software\Microsoft\Windows\Windows Error Reporting" "Disabled" 1

if ($Tweaks.APPLY_TASKBAR_SECONDS) {
    Write-Host "  -> Abilitazione dei secondi nell'orologio della barra delle applicazioni..."
    Set-RegValue "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "ShowSecondsInSystemClock" 1
}
Write-ProgressMessage "Ottimizzazioni Varie e Office."

# --- Tweak Adattivi (Hardware) ---
Write-Host "  -> Applicazione Tweak Adattivi (CPU, Memoria)..."
if ($cpu.NumberOfCores -ge 6) {
    Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl" "Win32PrioritySeparation" 38
}
elseif ($cpu.NumberOfCores -eq 4) {
    Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl" "Win32PrioritySeparation" 26
}

if ($totalRamGB -ge 16) {
    Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" "DisablePagingExecutive" 1
}

if ($totalRamGB -gt 4) {
    Write-Host "  -> Ottimizzazione della soglia di divisione di Svchost..."
    # Il valore deve essere in KB. (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory è in byte.
    $svcHostValue = [Math]::Truncate((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1024)
    Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control" "SvcHostSplitThresholdInKB" $svcHostValue "QWord"
}

if ($Tweaks.APPLY_RAM_SCHEDULER) {
    try {
        $safePath = "$env:ProgramData\WindowsOptimizer"
        if (-not (Test-Path $safePath)) {
            New-Item -Path $safePath -ItemType Directory -Force -ErrorAction Stop | Out-Null
        }

        $sourceScript = "$PSScriptRoot\src\free_ram.ps1"
        $ramScriptPath = "$safePath\free_ram.ps1"

        if (Test-Path $sourceScript) {
            $needCopy = -not (Test-Path -LiteralPath $ramScriptPath)
            if (-not $needCopy) {
                try {
                    $hSrc = (Get-FileHash -LiteralPath $sourceScript -Algorithm SHA256 -ErrorAction Stop).Hash
                    $hDst = (Get-FileHash -LiteralPath $ramScriptPath -Algorithm SHA256 -ErrorAction Stop).Hash
                    if ($hSrc -ne $hDst) { $needCopy = $true }
                } catch { $needCopy = $true }
            }
            if ($needCopy) {
                Write-Host "Copia di free_ram.ps1 nella directory sicura di sistema..." -ForegroundColor Cyan
                Copy-Item -Path $sourceScript -Destination $ramScriptPath -Force -ErrorAction Stop
            } else {
                Write-Host "free_ram.ps1 gia' presente e identico: salto la copia." -ForegroundColor DarkGray
            }
        } else {
            Write-Warning "File free_ram.ps1 non trovato in $PSScriptRoot\src. Salto creazione task RAM."
        }

        if (Test-Path -LiteralPath $ramScriptPath) {
            $taskName = "free_ram"
            $action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ramScriptPath`"" -ErrorAction Stop
            $trigger = New-ScheduledTaskTrigger -AtLogOn -ErrorAction Stop
            $repetition = New-CimInstance -ClassName MSFT_TaskRepetitionPattern -Namespace "Root\Microsoft\Windows\TaskScheduler" -Property @{ Interval = "PT5M" } -ClientOnly -ErrorAction Stop
            $trigger.Repetition = $repetition
            $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Days 3) -ErrorAction Stop
            $settings.Hidden = $true
            $settings.AllowDemandStart = $true
            $settings.AllowHardTerminate = $true
            $settings.Compatibility = "Win8"
            $principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest -ErrorAction Stop

            Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
            Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -ErrorAction Stop | Out-Null

            Write-Host "Task '$taskName' creato con successo e reso persistente!" -ForegroundColor Green
        }
    }
    catch {
        Write-Warning "RAM Cleaner (free_ram) non installato per intero: $($_.Exception.Message). Se Bitdefender lo blocca puoi ignorare questo avviso. Continuo con gli altri tweak."
    }
    Write-ProgressMessage "Gestione RAM Cleaner elaborata."
}

if ($Tweaks.APPLY_MULTITASKING_TWEAK) {
    Write-Host "  -> Ottimizzazione Multitasking e Focus..."
    
    # Snap Assist e Layout
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "SnapAssist" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "EnableSnapLayouts" 0
    
    # Alt+Tab pulito (Solo finestre, niente tab Edge)
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "MultiTaskingAltTabFilter" 3
    
    # No Aero Shake (Scuotimento finestra)
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "DisallowShaking" 1
    
    # Focus Priority (Impedisce furto focus) - 200000ms = 3m circa
    Set-RegValue "HKCU:\Control Panel\Desktop" "ForegroundLockTimeout" 200000
    
    Write-ProgressMessage "Ottimizzazione Multitasking applicata."
}

$systemDrive = Get-PhysicalDisk | Where-Object { $_.DeviceID -match (Get-Partition | Where-Object { $_.DriveLetter -eq 'C' }).DiskNumber }
if ($systemDrive.BusType -eq 'NVMe') {
    Write-Host "  -> Ottimizzazione I/O per disco NVMe..."
    Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" "IoPageLockLimit" 524288
}

# --- Tweak Aggiuntivi (Mouse, ecc.) ---
Write-Host "  -> Disabilitazione accelerazione mouse..."
Set-RegValue "HKCU:\Control Panel\Mouse" "MouseSpeed" 0
Set-RegValue "HKCU:\Control Panel\Mouse" "MouseSensitivity" 10
Set-RegValue "HKCU:\Control Panel\Mouse" "MouseThreshold1" 0
Set-RegValue "HKCU:\Control Panel\Mouse" "MouseThreshold2" 0

Write-ProgressMessage "Applicazione Tweak Adattivi e Hardware."

if ($Tweaks.APPLY_DISABLE_WUDO) {
    Write-Host "  -> Disattivazione WUDO (Condivisione aggiornamenti P2P)..."
    Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization" "DODownloadMode" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\DeliveryOptimization" "SystemSettingsDownloadMode" 0
	Get-ScheduledTask -TaskPath "\Microsoft\Windows\DeliveryOptimization\" -ErrorAction SilentlyContinue | Disable-ScheduledTask -ErrorAction SilentlyContinue
}

# --- Tweak da Menu (AI, Edge, Bypass, ecc.) ---
if ($Tweaks.APPLY_DISABLE_AI) {
    Write-Host "  -> Disattivazione delle funzionalita' AI selezionate con metodi ufficiali Microsoft..."

    $validAiOptions = @('COPILOT', 'RECALL', 'CLICKTODO', 'SETTINGS_AI', 'PAINT_AI')
    $selAiOptions = @($AiOptions | ForEach-Object { $_.ToUpper().Trim() } | Where-Object { $validAiOptions -contains $_ } | Select-Object -Unique)
    if ($AiOptions.Count -gt 0 -and $selAiOptions.Count -eq 0) {
        Write-Warning "Nessuna sotto-opzione AI valida in -AiOptions: nessun componente AI modificato."
    }
    $doCopilot   = ($AiOptions.Count -eq 0 -or $selAiOptions -contains 'COPILOT')
    $doRecall    = ($AiOptions.Count -eq 0 -or $selAiOptions -contains 'RECALL')
    $doClickTodo = ($AiOptions.Count -eq 0 -or $selAiOptions -contains 'CLICKTODO')
    $doSettings  = ($AiOptions.Count -eq 0 -or $selAiOptions -contains 'SETTINGS_AI')
    $doPaint     = ($AiOptions.Count -eq 0 -or $selAiOptions -contains 'PAINT_AI')

    if ($doCopilot) {
        Write-Host "  -> [AI: Copilot] Blocco policy e rimozione app Microsoft.Copilot..."
        Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot" "TurnOffWindowsCopilot" 1
        Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" "RemoveMicrosoftCopilotApp" 1
        Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent" "DisableCopilotPinScreen" 1
        Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "ShowCopilotButton" 0

        # Rimozione standard Microsoft dell'app Copilot (solo se installata, senza toccare file di sistema)
        try {
            $copilotPkgs = @(Get-AppxPackage -Name 'Microsoft.Copilot' -AllUsers -ErrorAction Stop)
            foreach ($pkg in $copilotPkgs) {
                try {
                    Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers -ErrorAction Stop
                } catch {
                    Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop
                }
                Write-Host "  -> App Microsoft.Copilot disinstallata." -ForegroundColor Green
            }
            if ($copilotPkgs.Count -eq 0) { Write-Host "  -> App Microsoft.Copilot non installata: nessuna rimozione necessaria." -ForegroundColor DarkGray }
        } catch {
            Write-Warning "Disinstallazione app Copilot non riuscita ($($_.Exception.Message)): le policy anti-Copilot restano attive. Continuo."
        }

        # Rimuove anche il pacchetto preinstallato (provisioned) per evitare che ritorni per i nuovi utenti
        try {
            $copilotProv = @(Get-AppxProvisionedPackage -Online -ErrorAction Stop | Where-Object { $_.DisplayName -eq 'Microsoft.Copilot' })
            foreach ($prov in $copilotProv) {
                Remove-AppxProvisionedPackage -Online -PackageName $prov.PackageName -ErrorAction Stop | Out-Null
                Write-Host "  -> Pacchetto preinstallato Copilot rimosso." -ForegroundColor Green
            }
        } catch {
            Write-Warning "Rimozione preinstallazione Copilot non riuscita (non bloccante): $($_.Exception.Message)"
        }
    }

    if ($doRecall) {
        Write-Host "  -> [AI: Recall] Blocco salvataggio snapshot e rimozione componente Richiamo..."
        Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" "DisableAIDataAnalysis" 1
        Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" "AllowRecallEnablement" 0
        Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" "AllowRecallExport" 0

        # Se il componente facoltativo Recall e' ancora abilitato lo disattiva e ne rimuove i file senza riavviare
        # Il catch esterno vuoto assorbe il normale errore sulle build/SKU che non hanno il componente Recall
        try {
            $recallOpt = Get-WindowsOptionalFeature -Online -FeatureName 'Recall' -ErrorAction Stop
            if ($recallOpt -and $recallOpt.State -eq 'Enabled') {
                try {
                    Disable-WindowsOptionalFeature -Online -FeatureName 'Recall' -Remove -NoRestart -ErrorAction Stop | Out-Null
                    Write-Host "  -> Componente opzionale Recall disattivato (rimozione completata al prossimo riavvio)." -ForegroundColor Green
                } catch {
                    Write-Warning "Disattivazione diretta di Recall non riuscita: interverra' comunque la policy AllowRecallEnablement=0."
                }
            }
        } catch { }
    }

    if ($doClickTodo) {
        Write-Host "  -> [AI: Click to Do] Disattivazione Azioni con un clic..."
        Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" "DisableClickToDo" 1
    }

    if ($doSettings) {
        Write-Host "  -> [AI: Impostazioni] Disattivazione agente AI nella ricerca delle Impostazioni..."
        Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" "DisableSettingsAgent" 1
    }

    if ($doPaint) {
        Write-Host "  -> [AI: Paint] Disattivazione funzioni generative di Paint (Paint normale resta attivo)..."
        Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint" "DisableImageCreator" 1
        Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint" "DisableCocreator" 1
        Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint" "DisableGenerativeFill" 1
    }

    Write-ProgressMessage "Disattivazione funzionalita' AI."
}
if ($Tweaks.APPLY_BLOCK_EDGE_CHAT) {
    Write-Host "  -> Blocco della reinstallazione automatica di Edge e Chat..."
    Set-RegValue "HKLM:\SOFTWARE\Microsoft\EdgeUpdate" "DoNotUpdateToEdgeWithChromium" 1
    Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Communications" "ConfigureChatAutoInstall" 0
    Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Chat" "ChatIcon" 3
}

Write-ProgressMessage "Blocco reinstallazione Edge/Chat."

if ($Tweaks.APPLY_BYPASS_CHECKS) {
    Write-Host "  -> Applicazione Bypass per requisiti di sistema..."
    Set-RegValue "HKLM:\SYSTEM\Setup\LabConfig" "BypassTPMCheck" 1
    Set-RegValue "HKLM:\SYSTEM\Setup\LabConfig" "BypassSecureBootCheck" 1
    Set-RegValue "HKLM:\SYSTEM\Setup\LabConfig" "BypassRAMCheck" 1
    Set-RegValue "HKLM:\SYSTEM\Setup\MoSetup" "AllowUpgradesWithUnsupportedTPMOrCPU" 1
    Write-ProgressMessage "Applicazione Bypass requisiti sistema."
}

if ($Tweaks.APPLY_KERNEL_TWEAKS) {
    Write-Host "  -> Applicazione ottimizzazioni Kernel avanzate..."
    Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" "GlobalTimerResolutionRequests" 1
    # Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager" "HeapSegmentReserve" 1048576
    # Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager" "HeapSegmentCommit" 262144
    Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Services\ACPI\Parameters" "TscSyncPolicy" 1
    Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" "DpcWatchdogProfileOffset" 10000
    Write-ProgressMessage "Applicazione ottimizzazioni Kernel."
}

if ($Tweaks.APPLY_ULTIMATE_PERF) {
    Write-Host "  -> Sblocco e attivazione del piano energetico 'Prestazioni Eccellenti'..."
    $ultimateGuid = "e9a42b02-d5c9-4a9f-a1a9-346d110f6609"
    $planExists = (powercfg /list) -match $ultimateGuid
    
    if (-not $planExists) {
        Write-Host "     Creazione nuovo piano energetico..." -ForegroundColor Cyan
        powercfg -duplicatescheme $ultimateGuid | Out-Null
    } else {
        Write-Host "     Piano energetico gia' presente. Attivazione..." -ForegroundColor Cyan
    }
    powercfg -setactive $ultimateGuid
}

$activePowerSchemeGuid = (powercfg /getactivescheme).Split(" ")[3]

# --- Tweak Specifici CPU (da menu) ---
if ($Tweaks.APPLY_AMD_HPET_TWEAK) {
    Write-Host "  -> [CPU AMD] Disabilitazione di HPET a livello di sistema operativo..."
    bcdedit /set useplatformclock false
}
if ($Tweaks.APPLY_AMD_CORE_PARKING_TWEAK) {
    Write-Host "  -> [CPU AMD] Disabilitazione Core Parking (mantiene tutti i core attivi)..."
    $coreParkingGuid = "0cc5b647-c1df-4637-891a-edc2142377ea"
    powercfg /setacvalueindex $activePowerSchemeGuid "SUB_PROCESSOR" $coreParkingGuid 100
    powercfg /setdcvalueindex $activePowerSchemeGuid "SUB_PROCESSOR" $coreParkingGuid 100
}
if ($Tweaks.APPLY_INTEL_TSX_TWEAK) {
    Write-Host "  -> [CPU INTEL] Disabilitazione delle estensioni TSX..."
    Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Kernel" "DisableTsx" 1
}
if ($Tweaks.APPLY_INTEL_BOOST_TWEAK) {
    Write-Host "  -> [CPU INTEL] Impostazione modalita' boost CPU su 'Aggressiva'..."
    $boostModeGuid = "45bcc044-d885-43e2-8605-ee0f443d58b5"
    powercfg /setacvalueindex $activePowerSchemeGuid "SUB_PROCESSOR" $boostModeGuid 2
    powercfg /setdcvalueindex $activePowerSchemeGuid "SUB_PROCESSOR" $boostModeGuid 2
}

# --- Tweak PC Datato (da menu) ---
if ($Tweaks.APPLY_UNLOADDLL_TWEAK) {
    Write-Host "  -> [PC DATATO] Abilitazione forzata dell'unload delle DLL..."
    Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer" "AlwaysUnloadDll" 1
}

# --- Disabilitazione Servizi ---
Write-Host "  -> Disabilitazione di servizi non essenziali..."
Set-ServiceState "dmwappushservice" "Disabled"
Set-ServiceState "WerSvc" "Disabled"
Set-ServiceState "RemoteRegistry" "Disabled"
#Set-ServiceState "bthserv" "Disabled"
#Set-ServiceState "WMPNetworkSvc" "Disabled"
#Set-ServiceState "stisvc" "Disabled"
#Set-ServiceState "wlidsvc" "Disabled" rompe il login con laccount microsoft
Set-ServiceState "wlidsvc" "Manual"

if ($Tweaks.APPLY_DISABLE_PRINTER) {
    Write-Host "  -> Disabilitazione del servizio Spooler di stampa..."
    Set-ServiceState "spooler" "Disabled"
}
Write-ProgressMessage "Disabilitazione servizi non essenziali."

# === TWEAK AGGIUNTI (da da_aggiungere) ===
if ($Tweaks.APPLY_DISABLE_INDEXING_TWEAK) {
    Write-Host "  -> Disabilitazione servizio di indicizzazione Windows Search (WSearch)..."
    $service = Get-Service -Name "WSearch" -ErrorAction SilentlyContinue
    if ($service) {
        Stop-Service -Name "WSearch" -Force -ErrorAction SilentlyContinue
        Set-Service -Name "WSearch" -StartupType Disabled
        Write-Host "[OK] Servizio indicizzazione disabilitato." -ForegroundColor Green
    } else {
        Write-Host "[--] Servizio WSearch non trovato." -ForegroundColor Yellow
    }
    Write-ProgressMessage "Disabilitazione indicizzazione Windows Search."
}

if ($Tweaks.APPLY_DISABLE_USB_STANDBY_TWEAK) {
    Write-Host "  -> Disabilitazione USB Selective Suspend..."
    $path = "HKLM:\SYSTEM\CurrentControlSet\Services\USB\DisableSelectiveSuspend"
    if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
    Set-ItemProperty -Path $path -Name "DisableSelectiveSuspend" -Value 1 -Type DWord
    $path2 = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\2a737441-1930-4402-8d77-b2bebba308a3\48e6b7a6-50f5-4782-a5d4-53bb8f07e226"
    Set-ItemProperty -Path $path2 -Name "Attributes" -Value 2 -Type DWord
    powercfg -setacvalueindex SCHEME_CURRENT SUB_USB USB_SELECTIVE_SUSPEND 0
    powercfg -setdcvalueindex SCHEME_CURRENT SUB_USB USB_SELECTIVE_SUSPEND 0
    Write-ProgressMessage "Disabilitazione USB Selective Suspend."
}

if ($Tweaks.APPLY_FORCE_S3_SLEEP_TWEAK) {
    Write-Host "  -> Forzatura sleep S3 tradizionale (se supportato dal firmware)..."
    $path = "HKLM:\SYSTEM\CurrentControlSet\Control\Power"
    Set-ItemProperty -Path $path -Name "PlatformAoAcOverride" -Value 0 -Type DWord
    powercfg -setacvalueindex SCHEME_CURRENT SUB_SLEEP RTC_WAKE 0
    powercfg -setdcvalueindex SCHEME_CURRENT SUB_SLEEP RTC_WAKE 0
    powercfg /setavailablesleepstates
    Write-ProgressMessage "Forzatura sleep S3."
}

if ($Tweaks.APPLY_HIDE_ONEDRIVE_TWEAK) {
    Write-Host "  -> Nascondi OneDrive da Esplora File..."
    $path = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\{018D5C66-4533-4307-9B53-224DE2ED1FE6}"
    if (Test-Path $path) { Remove-Item -Path $path -Recurse -Force -ErrorAction SilentlyContinue }
    $path32 = "HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\{018D5C66-4533-4307-9B53-224DE2ED1FE6}"
    if (Test-Path $path32) { Remove-Item -Path $path32 -Recurse -Force -ErrorAction SilentlyContinue }
    $path2 = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\MyComputer\NameSpace\{018D5C66-4533-4307-9B53-224DE2ED1FE6}"
    if (Test-Path $path2) { Remove-Item -Path $path2 -Recurse -Force -ErrorAction SilentlyContinue }
    Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "ShowOneDriveAsShortCut" -Value 0 -Type DWord
    Write-ProgressMessage "Nascondi OneDrive da Esplora File."
}

if ($Tweaks.APPLY_DISABLE_ANIMATIONS_TWEAK) {
    Write-Host "  -> Disabilitazione animazioni visive non essenziali..."
    $desktop = "HKCU:\Control Panel\Desktop"
    $windowMetrics = "HKCU:\Control Panel\Desktop\WindowMetrics"
    $advanced = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
    $visualFX = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects"
    Set-RegValue $visualFX "VisualFXSetting" 3
    Set-RegValue $desktop "MenuShowDelay" 0
    Set-RegValue $desktop "DragFullWindows" "0" "String"
    Set-RegValue $desktop "SmoothScroll" 0
    Set-RegValue $desktop "FontSmoothingType" 2
    Set-RegValue $desktop "MinAnimate" "0" "String"
    Set-RegValue $windowMetrics "MinAnimate" "0" "String"
    Set-RegValue $advanced "ListviewAlphaSelect" 0
    Set-RegValue $advanced "ListviewShadow" 0
    Set-RegValue $advanced "TaskbarAnimations" 0
    Write-ProgressMessage "Disabilitazione animazioni visive non essenziali."
}

# ===================================================================
# === SCRIPT ESTERNI E COMPLETAMENTO ===
# ===================================================================
if (-not $Silent) {
    Write-ProgressMessage "Rimozione Bloatware."
    Write-Host "`n[*] Rimozione delle app preinstallate (Bloatware) tramite 'debloat.ps1'..." -ForegroundColor Yellow
    try {
        & "$PSScriptRoot\src\debloat.ps1" -ErrorAction Stop
    }
    catch {
        Write-Warning "Impossibile eseguire lo script 'debloat.ps1'. Potrebbe non esistere o contenere errori."
    }
}



# Write-Host "`n[*] Avvio pulizia file temporanei..." -ForegroundColor Yellow
# Start-Process -FilePath "$PSScriptRoot\CCleaner.bat"
# Write-ProgressMessage "Avvio pulizia file temporanei."

# --- Marcatore di Completamento ---
Set-Content -Path $completionFile -Value "Completed on $(Get-Date)"
Set-ItemProperty -Path $completionFile -Name Attributes -Value ([IO.FileAttributes]::Hidden)

# ===================================================================
# === FINE ===
# ===================================================================
Write-Host "`n===================================================================" -ForegroundColor Green
Write-ProgressMessage "Finalizzazione."
Write-Host "=== OTTIMIZZAZIONE COMPLETATA ===" -ForegroundColor White
Write-Host "===================================================================" -ForegroundColor Green
if (-not $Silent) {
    Write-Host "E' necessario riavviare il sistema per applicare tutte le modifiche." -ForegroundColor Yellow
    Restart-Computer -Force -Delay 60 -Message "Riavvio programmato in 60 secondi per completare l'ottimizzazione."
} else {
    Write-Host "[*] Modalita' silenziosa: nessun riavvio automatico. Riavvia il PC manualmente quando vuoi." -ForegroundColor Yellow
}

Pop-Location
if ($Silent) { exit 0 }
