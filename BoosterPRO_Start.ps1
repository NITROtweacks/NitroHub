function Test-IsAdmin {
    $currentUser = New-Object Security.Principal.WindowsPrincipal $([Security.Principal.WindowsIdentity]::GetCurrent())
    return $currentUser.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-IsAdmin)) {
    try {
        $scriptPath = $MyInvocation.MyCommand.Path
        Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`"" -Verb RunAs -ErrorAction Stop
    } catch {
        Write-Error "Impossibile riavviare lo script come amministratore. Interruzione."
        Read-Host "Premere Invio per uscire."
    }
    exit
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

[System.Windows.Forms.Application]::EnableVisualStyles()

# ===================================================================
# === 0. HELPER & FIX ACCENTI ===
# ===================================================================
function Get-Txt {
    param($t)
    if ($null -eq $t) { return "" }
    $t = $t -replace "à", [char]224
    $t = $t -replace "è", [char]232
    $t = $t -replace "ì", [char]236
    $t = $t -replace "ò", [char]242
    $t = $t -replace "ù", [char]249
    $t = $t -replace "È", [char]200
    return $t
}

# ===================================================================
# === 1. LOGICA COLORI & LOGO DINAMICO (RIPRISTINATA) ===
# ===================================================================
try {
    $regColor = [Microsoft.Win32.Registry]::GetValue("HKEY_CURRENT_USER\Software\Microsoft\Windows\DWM", "AccentColor", 0)
    if ($regColor -ne 0) {
        $r = $regColor -band 0xFF; $g = ($regColor -band 0xFF00) -shr 8; $b = ($regColor -band 0xFF0000) -shr 16
        $colorAccent = [System.Drawing.Color]::FromArgb(255, $r, $g, $b)
    } else { $colorAccent = [System.Drawing.Color]::FromArgb(0, 150, 255) }
} catch { $colorAccent = [System.Drawing.Color]::FromArgb(0, 150, 255) }

function Get-LogoColor {
    param($path)
    try {
        $bmp = New-Object System.Drawing.Bitmap($path)
        $sampleColor = $bmp.GetPixel($bmp.Width/2, $bmp.Height/2)
        $bmp.Dispose()
        return $sampleColor
    } catch { return [System.Drawing.Color]::White }
}

function Get-ColorDist {
    param($c1, $c2)
    return [Math]::Sqrt([Math]::Pow($c1.R - $c2.R, 2) + [Math]::Pow($c1.G - $c2.G, 2) + [Math]::Pow($c1.B - $c2.B, 2))
}

$logoFiles = @("$PSScriptRoot\src\LOGHO 1.png", "$PSScriptRoot\src\LOGHO 2.png", "$PSScriptRoot\src\LOGHO 3.png")
$bestLogo = $null
$minDist = 10000
foreach ($file in $logoFiles) {
    if (Test-Path $file) {
        $lColor = Get-LogoColor $file
        $dist = Get-ColorDist $lColor $colorAccent
        if ($dist -lt $minDist) { $minDist = $dist; $bestLogo = $file }
    }
}

$colorBg   = [System.Drawing.Color]::FromArgb(18, 18, 18)
$colorSide = [System.Drawing.Color]::FromArgb(12, 12, 12)
$colorRow  = [System.Drawing.Color]::FromArgb(25, 25, 25)
$colorText = [System.Drawing.Color]::FromArgb(230, 230, 230)

$GlobalState = @{
    SelectedRegistry = New-Object System.Collections.Generic.List[PSObject]
    SelectedInternet = New-Object System.Collections.Generic.List[PSObject]
    AppliedRegistry  = New-Object System.Collections.Generic.List[string]
    AppliedInternet  = New-Object System.Collections.Generic.List[string]
    ListViews        = New-Object System.Collections.Generic.List[System.Windows.Forms.ListView]
    CurrentInfo      = ""
    AiOptions        = @()
}

# ===================================================================
# === 2. FUNZIONI DI STATO & NAVIGAZIONE ===
# ===================================================================
function Has-UnsavedChanges {
    if ($GlobalState.SelectedRegistry.Count -gt 0) { return $true }
    if ($GlobalState.SelectedInternet.Count -gt 0) { return $true }
    foreach ($lv in $GlobalState.ListViews) {
        if ($lv.CheckedItems.Count -gt 0) { return $true }
    }
    return $false
}

$lblGuide = New-Object System.Windows.Forms.Label
$lblGuide.Text = "Clicca sul pulsante 'seleziona' per selezionare i tweak da applicare"; $lblGuide.ForeColor = [System.Drawing.Color]::Gray; $lblGuide.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Italic)
$lblGuide.AutoSize = $true; $lblGuide.Margin = New-Object System.Windows.Forms.Padding(10, 0, 0, 10)

function Update-UIState {
    param($ApplyBtn)
    $hasChanges = Has-UnsavedChanges
    if ($null -ne $ApplyBtn) {
        if ($hasChanges) {
            $ApplyBtn.Enabled = $true
            $ApplyBtn.Text = $ApplyBtn.Tag.OriginalText
            $ApplyBtn.BackColor = $colorAccent
        }
    }
}

# ===================================================================
# === 3. COSTRUZIONE GUI ===
# ===================================================================
$Form = New-Object System.Windows.Forms.Form
$Form.Text = "BoosterPRO Hub - 5.0.2"
$Form.Size = New-Object System.Drawing.Size(1000, 850)
$Form.BackColor = $colorBg
$Form.StartPosition = "CenterScreen"
$Form.FormBorderStyle = "FixedDialog"
$Form.MaximizeBox = $false

$RootTable = New-Object System.Windows.Forms.TableLayoutPanel
$RootTable.Dock = "Fill"; $RootTable.ColumnCount = 3
$RootTable.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute, 220))) | Out-Null
$RootTable.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent, 100))) | Out-Null
$RootTable.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute, 0))) | Out-Null
$Form.Controls.Add($RootTable)

# --- SIDEBAR ---
$PanelSide = New-Object System.Windows.Forms.FlowLayoutPanel
$PanelSide.Dock = "Fill"; $PanelSide.BackColor = $colorSide; $PanelSide.FlowDirection = "TopDown"
$RootTable.Controls.Add($PanelSide, 0, 0)

$pbLogo = New-Object System.Windows.Forms.PictureBox
$pbLogo.Size = New-Object System.Drawing.Size(180, 100); $pbLogo.SizeMode = "Zoom"; $pbLogo.Margin = New-Object System.Windows.Forms.Padding(20, 30, 20, 20)
if ($bestLogo) { $pbLogo.Image = [System.Drawing.Image]::FromFile($bestLogo) }
$PanelSide.Controls.Add($pbLogo)

# --- AREA CENTRALE ---
$PanelCenter = New-Object System.Windows.Forms.TableLayoutPanel
$PanelCenter.Dock = "Fill"; $PanelCenter.RowCount = 2
$PanelCenter.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute, 60))) | Out-Null
$PanelCenter.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent, 100))) | Out-Null
$RootTable.Controls.Add($PanelCenter, 1, 0)

$lblHeader = New-Object System.Windows.Forms.Label
$lblHeader.Text = "BOOSTERPRO HUB"; $lblHeader.ForeColor = $colorAccent; $lblHeader.Font = New-Object System.Drawing.Font("Segoe UI", 14, [System.Drawing.FontStyle]::Bold)
$lblHeader.TextAlign = "MiddleCenter"; $lblHeader.Dock = "Fill"
$PanelCenter.Controls.Add($lblHeader, 0, 0)

$TabControl = New-Object System.Windows.Forms.TabControl
$TabControl.Appearance = "FlatButtons"; $TabControl.ItemSize = New-Object System.Drawing.Size(0, 1); $TabControl.SizeMode = "Fixed"; $TabControl.Dock = "Fill"
$PanelCenter.Controls.Add($TabControl, 0, 1)

# --- PANNELLO DETTAGLI ---
$PanelDetails = New-Object System.Windows.Forms.Panel
$PanelDetails.Dock = "Fill"; $PanelDetails.BackColor = $colorSide; $PanelDetails.Padding = New-Object System.Windows.Forms.Padding(25)
$RootTable.Controls.Add($PanelDetails, 2, 0)

$txtDetails = New-Object System.Windows.Forms.RichTextBox
$txtDetails.Dock = "Fill"; $txtDetails.BackColor = $colorSide; $txtDetails.ForeColor = $colorText; $txtDetails.BorderStyle = "None"; $txtDetails.ReadOnly = $true; $txtDetails.Font = New-Object System.Drawing.Font("Segoe UI", 10)
$PanelDetails.Controls.Add($txtDetails)

# Sotto-pannello opzioni AI dentro i Dettagli (si vede solo per il tweak AI; Dock Bottom dopo il Fill)
$AiOptionDefs = @(
    @{ Id = 'COPILOT';     Label = "Copilot + rimozione app Copilot"; Tip = "Disattiva Copilot, nasconde icona e suggerimenti e disinstalla l'app Microsoft.Copilot se presente (metodo standard Microsoft)." },
    @{ Id = 'RECALL';      Label = "Recall / Richiamo (snapshot)";    Tip = "Blocca il salvataggio degli snapshot, li elimina e disattiva/rimuove il componente opzionale Recall." },
    @{ Id = 'CLICKTODO';   Label = "Click to Do (Azioni con un clic)";Tip = "Disattiva Click to Do (analisi AI dello schermo) tramite la policy ufficiale Microsoft." },
    @{ Id = 'SETTINGS_AI'; Label = "Agente AI nelle Impostazioni";    Tip = "Disattiva l'agente AI nella ricerca delle Impostazioni. La ricerca normale delle Impostazioni continua a funzionare." },
    @{ Id = 'PAINT_AI';    Label = "Funzioni AI in Paint";            Tip = "Disattiva Image Creator, Cocreator e Riempimento generativo. Paint normale continua a funzionare." }
)
$aiOptPanel = New-Object System.Windows.Forms.Panel
$aiOptPanel.Dock = "Bottom"; $aiOptPanel.Height = 268; $aiOptPanel.BackColor = $colorSide; $aiOptPanel.Visible = $false
$PanelDetails.Controls.Add($aiOptPanel)

$aiTip = New-Object System.Windows.Forms.ToolTip
$lblAiHdr = New-Object System.Windows.Forms.Label
$lblAiHdr.Text = "COSA DISATTIVARE (voci senza spunta = non toccate):"; $lblAiHdr.ForeColor = $colorAccent; $lblAiHdr.Font = New-Object System.Drawing.Font("Segoe UI", 8, [System.Drawing.FontStyle]::Bold); $lblAiHdr.Location = New-Object System.Drawing.Point(0, 4); $lblAiHdr.AutoSize = $true
$aiOptPanel.Controls.Add($lblAiHdr)

$aiChecks = @()
$yAi = 28
foreach ($def in $AiOptionDefs) {
    $cb = New-Object System.Windows.Forms.CheckBox
    $cb.Text = $def.Label; $cb.Tag = $def.Id
    $cb.Location = New-Object System.Drawing.Point(2, $yAi); $cb.Size = New-Object System.Drawing.Size(292, 28)
    $cb.ForeColor = $colorText; $cb.Font = New-Object System.Drawing.Font("Segoe UI", 9)
    $cb.Checked = ($GlobalState.AiOptions -contains $def.Id)
    $aiTip.SetToolTip($cb, $def.Tip)
    $aiOptPanel.Controls.Add($cb)
    $aiChecks += $cb
    $yAi += 33
}

$lblAiCount = New-Object System.Windows.Forms.Label
$lblAiCount.Text = "0/5 selezionate - riga AI: seleziona"
$lblAiCount.Location = New-Object System.Drawing.Point(2, 198); $lblAiCount.Size = New-Object System.Drawing.Size(292, 20)
$lblAiCount.ForeColor = $colorText; $lblAiCount.Font = New-Object System.Drawing.Font("Segoe UI", 8, [System.Drawing.FontStyle]::Italic)
$aiOptPanel.Controls.Add($lblAiCount)

$btnAiAll = New-Object System.Windows.Forms.Button
$btnAiAll.Text = "Tutte"; $btnAiAll.Size = New-Object System.Drawing.Size(142, 28); $btnAiAll.Location = New-Object System.Drawing.Point(0, 226)
$btnAiAll.FlatStyle = "Flat"; $btnAiAll.ForeColor = $colorAccent; $btnAiAll.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(60,60,60)
$aiOptPanel.Controls.Add($btnAiAll)

$btnAiNone = New-Object System.Windows.Forms.Button
$btnAiNone.Text = "Nessuna (seleziona)"; $btnAiNone.Size = New-Object System.Drawing.Size(142, 28); $btnAiNone.Location = New-Object System.Drawing.Point(150, 226)
$btnAiNone.FlatStyle = "Flat"; $btnAiNone.ForeColor = $colorText; $btnAiNone.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(60,60,60)
$aiOptPanel.Controls.Add($btnAiNone)

# Allinea riga AI e caselle: $FromRow=$true porta le caselle allo stato della riga; altrimenti le spunte comandano la riga
$btnAiS = $null; $aiTweakObj = $null
$SyncAiOptions = {
    param($FromRow = $false)
    if ($FromRow -and $null -ne $btnAiS -and $btnAiS.Enabled) {
        $turnOn = ($btnAiS.Text -eq 'SELEZIONATO')
        foreach ($cb in $aiChecks) { if ($cb.Checked -ne $turnOn) { $cb.Checked = $turnOn } }
    }
    $sel = @($aiChecks | Where-Object { $_.Checked } | ForEach-Object { $_.Tag })
    $GlobalState.AiOptions = $sel
    if ($null -ne $btnAiS -and $btnAiS.Enabled -and $null -ne $aiTweakObj) {
        $hasAi = $false
        foreach ($s in $GlobalState.SelectedRegistry) { if ($s.ID -eq 'AI') { $hasAi = $true } }
        $wantOn = ($sel.Count -gt 0)
        if ($wantOn -and $btnAiS.Text -eq "seleziona") {
            $btnAiS.Text = "SELEZIONATO"; $btnAiS.ForeColor = [System.Drawing.Color]::SeaGreen; $btnAiS.FlatAppearance.BorderColor = [System.Drawing.Color]::SeaGreen
        } elseif (-not $wantOn -and $btnAiS.Text -eq "SELEZIONATO") {
            $btnAiS.Text = "seleziona"; $btnAiS.ForeColor = [System.Drawing.Color]::Gray; $btnAiS.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(60,60,60)
        }
        if ($wantOn -and -not $hasAi) { $GlobalState.SelectedRegistry.Add($aiTweakObj); Update-UIState ($applyPanelReg.Controls[0]) }
        elseif (-not $wantOn -and $hasAi) { $GlobalState.SelectedRegistry.Remove($aiTweakObj); Update-UIState ($applyPanelReg.Controls[0]) }
    }
    $rowState = if ($null -ne $btnAiS -and $btnAiS.Text -eq 'SELEZIONATO') { 'SELEZIONATO' } else { 'seleziona' }
    $lblAiCount.Text = "$($sel.Count)/5 selezionate - riga AI: $rowState"
}
$btnAiAll.Add_Click({ foreach ($cb in $aiChecks) { $cb.Checked = $true } })
$btnAiNone.Add_Click({ foreach ($cb in $aiChecks) { $cb.Checked = $false } })
foreach ($cb in $aiChecks) { $cb.Add_CheckedChanged({ &$SyncAiOptions }) }
& $SyncAiOptions

$ToggleInfo = {
    param($Name, $Desc, $ShowAiOptions = $false)
    if ($GlobalState.CurrentInfo -eq $Name) {
        $aiOptPanel.Visible = $false
        $RootTable.ColumnStyles[2].Width = 0; $Form.Width = 1000; $GlobalState.CurrentInfo = ""
    } else {
        $aiOptPanel.Visible = [bool]$ShowAiOptions
        $txtDetails.Clear()
        $txtDetails.SelectionFont = New-Object System.Drawing.Font("Segoe UI", 12, [System.Drawing.FontStyle]::Bold); $txtDetails.SelectionColor = $colorAccent
        $txtDetails.AppendText("$Name`r`n`r`n")
        $txtDetails.SelectionFont = New-Object System.Drawing.Font("Segoe UI", 10); $txtDetails.SelectionColor = $colorText
        $txtDetails.AppendText($Desc)
        if ($ShowAiOptions) {
            $txtDetails.AppendText("`r`n`r`nQui sotto scegli singolarmente cosa disattivare: la selezione e' salvata subito. Togliendo tutte le spunte il tweak torna su seleziona.")
        }
        $RootTable.ColumnStyles[2].Width = 350; $Form.Width = 1350; $GlobalState.CurrentInfo = $Name
    }
}

# ===================================================================
# === 4. MODULI UI ===
# ===================================================================

function Add-NavBtn {
    param($Text, $Idx)
    $btn = New-Object System.Windows.Forms.Button
    $btn.Text = $Text; $btn.Size = New-Object System.Drawing.Size(220, 55); $btn.FlatStyle = "Flat"; $btn.FlatAppearance.BorderSize = 0; $btn.ForeColor = [System.Drawing.Color]::Gray; $btn.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
    $btn.TextAlign = "MiddleLeft"; $btn.Padding = New-Object System.Windows.Forms.Padding(25, 0, 0, 0)
    $btn.Add_Click({
        if (Has-UnsavedChanges) {
            [System.Windows.Forms.MessageBox]::Show("Applica le modifiche prima di cambiare sezione!", "Attenzione", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
            return
        }
        $TabControl.SelectedIndex = $Idx
        foreach($c in $PanelSide.Controls) { if($c -is [System.Windows.Forms.Button]) { $c.ForeColor = [System.Drawing.Color]::Gray; $c.BackColor = $colorSide } }
        $this.ForeColor = $colorText; $this.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
    }.GetNewClosure())
    $PanelSide.Controls.Add($btn)
}

function Create-ApplyPanel {
    param($ActionText, $ClearCallback)
    $p = New-Object System.Windows.Forms.Panel; $p.Height = 80; $p.Dock = "Bottom"; $p.Padding = New-Object System.Windows.Forms.Padding(20, 15, 20, 15)
    $btn = New-Object System.Windows.Forms.Button; $btn.Text = $ActionText; $btn.Dock = "Fill"; $btn.FlatStyle = "Flat"; $btn.BackColor = $colorAccent; $btn.ForeColor = [System.Drawing.Color]::White; $btn.Font = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
    $btn.Tag = @{ OriginalText = $ActionText; IsSimulation = $true }
    $btn.Add_Click({
        if ($this.Tag.IsSimulation) { [System.Windows.Forms.MessageBox]::Show("Operazione completata con successo (Simulazione)", "BoosterPRO") }
        &$ClearCallback $this
        $this.Text = "COMPLETATO"
        $this.Enabled = $false
        $this.BackColor = [System.Drawing.Color]::FromArgb(40, 40, 40)
        Update-UIState $this
    }.GetNewClosure())
    $p.Controls.Add($btn)
    return $p
}

function Create-RealApplyPanel {
    param($ActionText, $ActionCallback)
    $p = New-Object System.Windows.Forms.Panel; $p.Height = 80; $p.Dock = "Bottom"; $p.Padding = New-Object System.Windows.Forms.Padding(20, 15, 20, 15)
    $btn = New-Object System.Windows.Forms.Button; $btn.Text = $ActionText; $btn.Dock = "Fill"; $btn.FlatStyle = "Flat"; $btn.BackColor = $colorAccent; $btn.ForeColor = [System.Drawing.Color]::White; $btn.Font = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
    $btn.Tag = @{ OriginalText = $ActionText }
    $btn.Add_Click({
        $btn.Enabled = $false; $btn.Text = "IN ESECUZIONE..."; [System.Windows.Forms.Application]::DoEvents()
        $handled = &$ActionCallback $btn
        if (-not $handled) {
            $btn.Text = "COMPLETATO"; $btn.BackColor = [System.Drawing.Color]::FromArgb(40, 40, 40)
            Update-UIState $btn
        }
    }.GetNewClosure())
    $p.Controls.Add($btn)
    return $p
}

# --- PAGE REGISTRO ---
$tpReg = New-Object System.Windows.Forms.TabPage; $tpReg.BackColor = $colorBg; $TabControl.TabPages.Add($tpReg) | Out-Null
$applyPanelReg = Create-RealApplyPanel "APPLICA TWEAK REGISTRO" {
    param($btn)
    $appliedItems = @($GlobalState.SelectedRegistry)
    $ids = @($appliedItems | ForEach-Object { $_.ID })
    if ($ids.Count -eq 0) {
        $logBoxReg.AppendText("[--] Nessun tweak selezionato.`r`n")
        $logBoxReg.ScrollToCaret()
        $btn.Enabled = $true; $btn.Text = $btn.Tag.OriginalText; $btn.BackColor = $colorAccent
        return $true
    }
    $logBoxReg.AppendText("=== Applicazione tweak Registro: $($ids.Count) selezionati ===`r`n")
    $logBoxReg.ScrollToCaret()
    $regScript = Join-Path $PSScriptRoot "reg.ps1"
    $stamp = [guid]::NewGuid().ToString('N')
    $outFile = Join-Path $env:TEMP "boosterpro_reg_$stamp.out.log"
    $errFile = Join-Path $env:TEMP "boosterpro_reg_$stamp.err.log"
    $exitFile = Join-Path $env:TEMP "boosterpro_reg_$stamp.exit.txt"
    $idsArg = "@(" + (($ids | ForEach-Object { "'$_'" }) -join ',') + ")"
    $aiOptionsArg = ""
    if ($ids -contains 'AI' -and @($GlobalState.AiOptions).Count -gt 0) {
        $aiOptionsArg = " -AiOptions @(" + (($GlobalState.AiOptions | ForEach-Object { "'$_'" }) -join ',') + ")"
        $logBoxReg.AppendText("[*] AI sotto-opzioni passate a reg.ps1: $($GlobalState.AiOptions -join ', ')`r`n")
    }
    # Con -Redirect*, PS 5.1 chiude l'handle del Process: ExitCode resta null. Il finally scrive l'exit code reale su file.
    $cmd = "[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding(`$false); try { & '$regScript' -Silent -ApplyOnly ${idsArg}${aiOptionsArg} *>&1 | ForEach-Object { [string]`$_ } } catch { Write-Output ('ERRORE FATALE: ' + `$_.Exception.Message); `$global:__bpRegErr = 1 } finally { `$ec = `$LASTEXITCODE; if (`$global:__bpRegErr) { `$ec = 1 }; if (`$null -eq `$ec) { `$ec = 0 }; [System.IO.File]::WriteAllText('$exitFile', [string]`$ec) }"
    $argList = "-NoProfile -ExecutionPolicy Bypass -Command `"$cmd`""
    try {
        $proc = Start-Process -FilePath "powershell.exe" -ArgumentList $argList -RedirectStandardOutput $outFile -RedirectStandardError $errFile -WindowStyle Hidden -PassThru -ErrorAction Stop
    } catch {
        $logBoxReg.AppendText("[ERRORE] Avvio reg.ps1 fallito: $($_.Exception.Message)`r`n")
        $logBoxReg.ScrollToCaret()
        $btn.Enabled = $true; $btn.Text = $btn.Tag.OriginalText; $btn.BackColor = $colorAccent
        return $true
    }

    # Timer piatto: stato in $timer.Tag, niente scriptblock annidati (perdono lo scope col GetNewClosure)
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 250
    $timer.Tag = @{ OutPos = 0L; ErrPos = 0L; ExitSeen = $false; Done = $false; ExitFile = $exitFile }
    $utf8Enc = New-Object System.Text.UTF8Encoding($false)
    $timer.Add_Tick({
        if ($timer.Tag.Done) { return }
        try {
            foreach ($item in @(@{ P = $outFile; K = 'OutPos' }, @{ P = $errFile; K = 'ErrPos' })) {
                if (-not (Test-Path $item.P)) { continue }
                $fs = $null; $sr = $null
                try {
                    $fs = New-Object System.IO.FileStream($item.P, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, ([System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete))
                    $pos = [long]$timer.Tag[$item.K]
                    if ($pos -gt $fs.Length) { $pos = 0L }
                    [void]$fs.Seek($pos, [System.IO.SeekOrigin]::Begin)
                    $sr = New-Object System.IO.StreamReader($fs, $utf8Enc, $false)
                    $txt = $sr.ReadToEnd()
                    $timer.Tag[$item.K] = $fs.Position
                    if ($txt) {
                        $logBoxReg.AppendText($txt)
                        $logBoxReg.SelectionStart = $logBoxReg.TextLength
                        $logBoxReg.ScrollToCaret()
                    }
                } catch {
                } finally {
                    if ($null -ne $sr) { $sr.Dispose() }
                    if ($null -ne $fs) { $fs.Dispose() }
                }
            }

            if ($proc.HasExited) {
                # Un tick extra per leggere le ultime righe scritte su disco
                if (-not $timer.Tag.ExitSeen) { $timer.Tag.ExitSeen = $true; return }
                $timer.Tag.Done = $true
                $timer.Stop()
                $code = -1
                try { if (Test-Path $timer.Tag.ExitFile) { $code = [int]((Get-Content $timer.Tag.ExitFile -Raw).Trim()) } } catch { $code = -1 }
                $logBoxReg.AppendText("=== Applicazione terminata (ExitCode: $code) ===`r`n")
                $logBoxReg.SelectionStart = $logBoxReg.TextLength
                $logBoxReg.ScrollToCaret()
                if ($code -eq 0) {
                    foreach($t in $appliedItems) {
                        if ($GlobalState.AppliedRegistry -notcontains $t.ID) { $GlobalState.AppliedRegistry.Add($t.ID) }
                        $GlobalState.SelectedRegistry.Remove($t)
                    }
                    foreach($r in $flowReg.Controls) {
                        foreach($c in $r.Controls) {
                            if ($c -is [System.Windows.Forms.Button] -and $ids -contains $c.Tag) {
                                $c.Enabled = $false; $c.Text = "SELEZIONATO"; $c.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(30, 60, 40)
                            }
                        }
                    }
                    $btn.Text = "COMPLETATO"; $btn.BackColor = [System.Drawing.Color]::FromArgb(40, 40, 40)
                    Update-RegStatusDots -OnlyIds $ids
                    Update-UIState $btn
                } else {
                    $btn.Enabled = $true; $btn.Text = $btn.Tag.OriginalText; $btn.BackColor = $colorAccent
                }
                Remove-Item $outFile, $errFile, $timer.Tag.ExitFile -Force -ErrorAction SilentlyContinue
                $timer.Dispose()
            }
        } catch {
            $timer.Tag.Done = $true
            $timer.Stop()
            $logBoxReg.AppendText("[ERRORE lettura log] $($_.Exception.Message)`r`n")
            $btn.Enabled = $true; $btn.Text = $btn.Tag.OriginalText; $btn.BackColor = $colorAccent
        }
    }.GetNewClosure())
    $timer.Start()
    return $true
}
# Stile compatto in riga (come DEBLOAT/SOFTWARE): pulsante a destra, log sotto
$applyPanelReg.Height = 45; $applyPanelReg.Padding = New-Object System.Windows.Forms.Padding(0)
$btnApplyReg = $applyPanelReg.Controls[0]
$btnApplyReg.Dock = "None"; $btnApplyReg.Location = New-Object System.Drawing.Point(490, 7); $btnApplyReg.Size = New-Object System.Drawing.Size(245, 32)
$btnApplyReg.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)

# --- Terminale/Log sezione REG ---
$logPanelReg = New-Object System.Windows.Forms.Panel; $logPanelReg.Height = 150; $logPanelReg.Dock = "Bottom"; $logPanelReg.Padding = New-Object System.Windows.Forms.Padding(10, 5, 10, 5)
$logBoxReg = New-Object System.Windows.Forms.RichTextBox; $logBoxReg.Dock = "Fill"; $logBoxReg.BackColor = [System.Drawing.Color]::Black; $logBoxReg.ForeColor = [System.Drawing.Color]::LightGreen; $logBoxReg.ReadOnly = $true; $logBoxReg.Font = New-Object System.Drawing.Font("Consolas", 9); $logBoxReg.ScrollBars = "Vertical"
$logPanelReg.Controls.Add($logBoxReg)

$flowReg = New-Object System.Windows.Forms.FlowLayoutPanel; $flowReg.Dock = "Fill"; $flowReg.AutoScroll = $true; $tpReg.Controls.Add($flowReg)
$flowReg.Controls.Add($lblGuide); $flowReg.SetFlowBreak($lblGuide, $true)

# Hardware detection (per filtrare tweak CPU/OS-specifici)
$regCpu = Get-CimInstance Win32_Processor
$regCpuMan = $regCpu.Manufacturer.Trim()
$regRamGB = [Math]::Truncate((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
$isIntel = $regCpuMan -eq "GenuineIntel"
$isAmd   = $regCpuMan -eq "AuthenticAMD"
$isWin11Reg = (Get-CimInstance Win32_OperatingSystem).BuildNumber -ge 22000

function Get-TweakAvailability($id) {
    switch ($id) {
        "INTEL_TSX"     { return $isIntel }
        "INTEL_BOOST"   { return $isIntel }
        "AMD_HPET"      { return $isAmd }
        "AMD_CORE_PARK" { return $isAmd }
        "UNLOADDLL"     { return $regRamGB -le 4 }
        "CLASSIC_CTX"   { return $isWin11Reg }
        "CLASSIC_RIBBON"{ return $isWin11Reg }
        "BYPASS_CHECK"  { return $isWin11Reg }
        "BLOCK_EDGE"    { return $isWin11Reg }
        default         { return $true }
    }
}

# === STATO TWEAK REGISTRO (pallini: applicato / parziale / default / diverso) ===
$RegStatusColors = @{
    Applied = [System.Drawing.Color]::FromArgb(46, 204, 113)
    Partial = [System.Drawing.Color]::FromArgb(241, 196, 15)
    Default = [System.Drawing.Color]::FromArgb(130, 130, 130)
    Custom  = [System.Drawing.Color]::FromArgb(231, 76, 60)
}
$script:RegStatusDots = @{}
$ADV = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$CDM = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
$WAI = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'
$RegChecks = @{
    KERNEL = @(
        @('HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel','GlobalTimerResolutionRequests',1),
        @('HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel','DpcWatchdogProfileOffset',10000),
        @('HKLM:\SYSTEM\CurrentControlSet\Services\ACPI\Parameters','TscSyncPolicy',1)
    )
    MULTITASKING = @(
        @($ADV,'SnapAssist',0), @($ADV,'EnableSnapLayouts',0), @($ADV,'MultiTaskingAltTabFilter',3), @($ADV,'DisallowShaking',1),
        @('HKCU:\Control Panel\Desktop','ForegroundLockTimeout',200000)
    )
    WINUPDATE = ,@('HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate','ExcludeWUDriversInQualityUpdate',1)
    WUDO = @(
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization','DODownloadMode',0),
        @('HKCU:\Software\Microsoft\Windows\CurrentVersion\DeliveryOptimization','SystemSettingsDownloadMode',0)
    )
    BINGSEARCH = @(
        @('HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Search','BingSearchEnabled',0),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search','DisableWebSearch',1),
        @('HKCU:\Software\Policies\Microsoft\Windows\Explorer','DisableSearchBoxSuggestions',1)
    )
    SUGGESTED_APPS = @(
        @($CDM,'ContentDeliveryAllowed',0), @($CDM,'SubscribedContentEnabled',0), @($CDM,'OemPreInstalledAppsEnabled',0),
        @($CDM,'PreInstalledAppsEnabled',0), @($CDM,'PreInstalledAppsEverEnabled',0), @($CDM,'SilentInstalledAppsEnabled',0),
        @($CDM,'SystemPaneSuggestionsEnabled',0), @($CDM,'SubscribedContent-310093Enabled',0), @($CDM,'SubscribedContent-314559Enabled',0),
        @($CDM,'SubscribedContent-314563Enabled',0), @($CDM,'SubscribedContent-338387Enabled',0), @($CDM,'SubscribedContent-338388Enabled',0),
        @($CDM,'SubscribedContent-338389Enabled',0), @($CDM,'SubscribedContent-338393Enabled',0), @($CDM,'RotatingLockScreenOverlayEnabled',0),
        @($CDM,'SoftLandingEnabled',0), @($CDM,'SubscribedContent-353694Enabled',0), @($CDM,'SubscribedContent-353696Enabled',0),
        @($CDM,'SubscribedContent-353698Enabled',0),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent','DisableWindowsConsumerFeatures',1),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent','DisableThirdPartySuggestions',1),
        @('HKCU:\Software\Policies\Microsoft\Windows\CloudContent','DisableThirdPartySuggestions',1),
        @('HKCU:\Software\Policies\Microsoft\Windows\CloudContent','DisableTailoredExperiencesWithDiagnosticData',1),
        @($ADV,'ShowSyncProviderNotifications',0), @($ADV,'Start_TrackProgs',0),
        @('HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo','Enabled',0),
        @('HKCU:\Control Panel\International\User Profile','HttpAcceptLanguageOptOut',1),
        @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location','Value','Deny'),
        @('HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location','Value','Deny')
    )
    AI = @(
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot','TurnOffWindowsCopilot',1),
        @($WAI,'RemoveMicrosoftCopilotApp',1), @($WAI,'DisableAIDataAnalysis',1), @($WAI,'AllowRecallEnablement',0),
        @($WAI,'AllowRecallExport',0), @($WAI,'DisableClickToDo',1), @($WAI,'DisableSettingsAgent',1),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent','DisableCopilotPinScreen',1),
        @($ADV,'ShowCopilotButton',0),
        @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint','DisableImageCreator',1),
        @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint','DisableCocreator',1),
        @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint','DisableGenerativeFill',1)
    )
    PRINTER = ,@('HKLM:\SYSTEM\CurrentControlSet\Services\spooler','Start',4)
    GAMEBAR = @(
        @('HKCU:\Software\Microsoft\GameBar','AllowAutoGameMode',0), @('HKCU:\Software\Microsoft\GameBar','AutoGameModeEnabled',0),
        @('HKLM:\SOFTWARE\Microsoft\PolicyManager\default\ApplicationManagement\AllowGameDVR','value',0),
        @('HKCU:\System\GameConfigStore','GameDVR_Enabled',0), @('HKCU:\System\GameConfigStore','GameDVR_FSEBehavior',2),
        @('HKCU:\System\GameConfigStore','GameDVR_FSEBehaviorMode',2), @('HKCU:\System\GameConfigStore','GameDVR_DXGIHonorFSEWindowsCompatible',1),
        @('HKCU:\System\GameConfigStore','GameDVR_HonorUserFSEBehaviorMode',1),
        @('HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR','AppCaptureEnabled',0),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR','AllowGameDVR',0)
    )
    STICKYKEYS = @(
        @('HKCU:\Control Panel\Accessibility\StickyKeys','Flags','506'),
        @('HKCU:\Control Panel\Accessibility\ToggleKeys','Flags','58'),
        @('HKCU:\Control Panel\Accessibility\Keyboard Response','Flags','122')
    )
    CLASSIC_CTX = ,@('HKCU:\SOFTWARE\CLASSES\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32','','')
    CLASSIC_RIBBON = ,@('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked','{e2bf9676-5f8f-435c-97eb-11607a5bedf7}','')
    BLOCK_EDGE = @(
        @('HKLM:\SOFTWARE\Microsoft\EdgeUpdate','DoNotUpdateToEdgeWithChromium',1),
        @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Communications','ConfigureChatAutoInstall',0),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Chat','ChatIcon',3)
    )
    LOCKSCREEN_BLUR = ,@('HKLM:\SOFTWARE\Policies\Microsoft\Windows\System','DisableAcrylicBackgroundOnLogon',1)
    TASKBAR_SEC = ,@($ADV,'ShowSecondsInSystemClock',1)
    INDEXING = ,@('HKLM:\SYSTEM\CurrentControlSet\Services\WSearch','Start',4)
    USB_STANDBY = @(
        @('HKLM:\SYSTEM\CurrentControlSet\Services\USB\DisableSelectiveSuspend','DisableSelectiveSuspend',1),
        @('HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\2a737441-1930-4402-8d77-b2bebba308a3\48e6b7a6-50f5-4782-a5d4-53bb8f07e226','Attributes',2)
    )
    S3_SLEEP = ,@('HKLM:\SYSTEM\CurrentControlSet\Control\Power','PlatformAoAcOverride',0)
    HIDE_ONEDRIVE = ,@($ADV,'ShowOneDriveAsShortCut',0)
    ANIMATIONS = @(
        @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects','VisualFXSetting',3),
        @('HKCU:\Control Panel\Desktop','MenuShowDelay',0), @('HKCU:\Control Panel\Desktop','DragFullWindows','0'),
        @('HKCU:\Control Panel\Desktop','SmoothScroll',0), @('HKCU:\Control Panel\Desktop','FontSmoothingType',2),
        @('HKCU:\Control Panel\Desktop','MinAnimate','0'), @('HKCU:\Control Panel\Desktop\WindowMetrics','MinAnimate','0'),
        @($ADV,'ListviewAlphaSelect',0), @($ADV,'ListviewShadow',0), @($ADV,'TaskbarAnimations',0)
    )
    BYPASS_CHECK = @(
        @('HKLM:\SYSTEM\Setup\LabConfig','BypassTPMCheck',1), @('HKLM:\SYSTEM\Setup\LabConfig','BypassSecureBootCheck',1),
        @('HKLM:\SYSTEM\Setup\LabConfig','BypassRAMCheck',1), @('HKLM:\SYSTEM\Setup\MoSetup','AllowUpgradesWithUnsupportedTPMOrCPU',1)
    )
    INTEL_TSX = ,@('HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Kernel','DisableTsx',1)
    UNLOADDLL = ,@('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer','AlwaysUnloadDll',1)
}

function Get-RegCheckState {
    param([string]$Path, $Name, $Expected, $Default = $null)
    $hive = $null; $sub = $null
    if ($Path -match '^(HKLM|HKCU):\\(.+)$') { $hive = $matches[1]; $sub = $matches[2] } else { return 'Absent' }
    $base = $null; $key = $null
    try {
        $h = if ($hive -eq 'HKLM') { [Microsoft.Win32.RegistryHive]::LocalMachine } else { [Microsoft.Win32.RegistryHive]::CurrentUser }
        $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey($h, [Microsoft.Win32.RegistryView]::Registry64)
        $key = $base.OpenSubKey($sub, $false)
        if ($null -eq $key) { return 'Absent' }
        $actual = $null
        if ([string]::IsNullOrEmpty($Name)) {
            if ($key.GetValueNames() -notcontains '') { return 'Absent' }
            $actual = $key.GetValue('')
        } else {
            if ($key.GetValueNames() -notcontains $Name) { return 'Absent' }
            $actual = $key.GetValue($Name)
        }
        if ($Expected -is [string]) {
            if ([string]$actual -ceq $Expected) { return 'Match' }
            if ($null -ne $Default -and [string]$actual -ceq [string]$Default) { return 'Absent' }
        } elseif ($null -ne $actual) {
            $a = [int64]$actual; $e = [int64]$Expected
            if ($a -lt 0) { $a += 4294967296 }
            if ($e -lt 0) { $e += 4294967296 }
            if ($a -eq $e) { return 'Match' }
            if ($null -ne $Default) {
                $d = [int64]$Default
                if ($d -lt 0) { $d += 4294967296 }
                if ($a -eq $d) { return 'Absent' }
            }
        }
        return 'PresentDifferent'
    } catch { return 'Absent' }
    finally { if ($null -ne $key) { $key.Dispose() }; if ($null -ne $base) { $base.Dispose() } }
}

function Get-RegPowerQueryValues {
    param([string]$SettingGuid)
    $vals = @()
    try {
        $out = & powercfg.exe /query SCHEME_CURRENT SUB_PROCESSOR $SettingGuid 2>$null
        foreach ($m in [regex]::Matches(($out -join "`n"), '0x([0-9a-fA-F]{8})')) { $vals += [Convert]::ToInt64($m.Groups[1].Value, 16) }
    } catch { }
    return $vals
}

function Get-RegExtraChecks {
    param([string]$Id)
    $res = @()
    switch ($Id) {
        'RAM_SCHED' {
            $taskOk = $false
            try { $taskOk = [bool](Get-ScheduledTask -TaskName 'free_ram' -ErrorAction SilentlyContinue) } catch { }
            if ($taskOk) { $res += 'Match' } else { $res += 'Absent' }
            if (Test-Path -LiteralPath (Join-Path $env:ProgramData 'WindowsOptimizer\free_ram.ps1')) { $res += 'Match' } else { $res += 'Absent' }
        }
        'ULTIMATE_PERF' {
            $g = 'e9a42b02-d5c9-4a9f-a1a9-346d110f6609'
            $active = ''
            try { $a = (& powercfg.exe /getactivescheme) -join ' '; $m = [regex]::Match($a, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'); if ($m.Success) { $active = $m.Value.ToLower() } } catch { }
            if ($active -eq $g) { $res += 'Match' }
            else {
                $exists = $false
                try { $l = (& powercfg.exe /list) -join ' '; $exists = $l.ToLower().Contains($g) } catch { }
                if ($exists) { $res += 'PresentDifferent' } else { $res += 'Absent' }
            }
        }
        'INTEL_BOOST' {
            $vals = @(Get-RegPowerQueryValues '45bcc044-d885-43e2-8605-ee0f443d58b5')
            if ($vals.Count -ge 2 -and @($vals | Where-Object { $_ -ne 2 }).Count -eq 0) { $res += 'Match' } else { $res += 'Absent' }
        }
        'AMD_CORE_PARK' {
            $vals = @(Get-RegPowerQueryValues '0cc5b647-c1df-4637-891a-edc2142377ea')
            if ($vals.Count -ge 2 -and @($vals | Where-Object { $_ -ne 100 }).Count -eq 0) { $res += 'Match' } else { $res += 'Absent' }
        }
        'AMD_HPET' {
            $val = $null
            try { $o = (& bcdedit.exe /enum '{current}') -join "`n"; $m = [regex]::Match($o, '(?im)useplatformclock\s+(\S+)'); if ($m.Success) { $val = $m.Groups[1].Value } } catch { }
            if ($val -and $val -match '^(No|False|false|0)$') { $res += 'Match' }
            elseif ($val) { $res += 'PresentDifferent' }
            else { $res += 'Absent' }
        }
    }
    return $res
}

function Get-RegTweakStatus {
    param([string]$Id)
    $states = @()
    if ($RegChecks.ContainsKey($Id)) {
        foreach ($c in $RegChecks[$Id]) { $states += Get-RegCheckState -Path $c[0] -Name $c[1] -Expected $c[2] }
    }
    $states += @(Get-RegExtraChecks $Id)
    $total = $states.Count
    if ($total -eq 0) { return @{ Key = 'Default'; Text = 'Stato sconosciuto' } }
    $match = @($states | Where-Object { $_ -eq 'Match' }).Count
    $diff = @($states | Where-Object { $_ -eq 'PresentDifferent' }).Count
    if ($match -eq $total) { return @{ Key = 'Applied'; Text = "Applicato ($match/$total)" } }
    if ($match -gt 0) { return @{ Key = 'Partial'; Text = "Parziale ($match/$total)" } }
    if ($diff -gt 0) { return @{ Key = 'Custom'; Text = "Valori presenti ma diversi ($diff/$total)" } }
    return @{ Key = 'Default'; Text = "Default / non applicato (0/$total)" }
}

function Update-RegStatusDots {
    param([string[]]$OnlyIds = @())
    if ($null -eq $script:RegStatusDots) { return }
    foreach ($id in @($script:RegStatusDots.Keys)) {
        if ($OnlyIds.Count -gt 0 -and $OnlyIds -notcontains $id) { continue }
        $st = Get-RegTweakStatus $id
        $dot = $script:RegStatusDots[$id]
        if ($null -ne $dot) {
            $dot.ForeColor = $RegStatusColors[$st.Key]
            if ($null -ne $script:RegTip) { $script:RegTip.SetToolTip($dot, $st.Text) }
        }
    }
}

# === STATO TWEAK INTERNET (stessi pallini del registro) ===
$script:NetStatusDots = @{}
$InternetRegChecks = @{
    SCALING = @(
        @('HKLM:\SOFTWARE\Microsoft\Internet Explorer\MAIN\FeatureControl\FEATURE_MAXCONNECTIONSPER1_0SERVER','explorer.exe',10),
        @('HKLM:\SOFTWARE\Microsoft\Internet Explorer\MAIN\FeatureControl\FEATURE_MAXCONNECTIONSPER1_0SERVER','iexplore.exe',10),
        @('HKLM:\SOFTWARE\Microsoft\Internet Explorer\MAIN\FeatureControl\FEATURE_MAXCONNECTIONSPERSERVER','explorer.exe',10),
        @('HKLM:\SOFTWARE\Microsoft\Internet Explorer\MAIN\FeatureControl\FEATURE_MAXCONNECTIONSPERSERVER','iexplore.exe',10),
        @('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\ServiceProvider','LocalPriority',4),
        @('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\ServiceProvider','HostsPriority',5),
        @('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\ServiceProvider','DnsPriority',6),
        @('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\ServiceProvider','NetbtPriority',7)
    )
    THROTTLING = @(
        @('HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile','NetworkThrottlingIndex',4294967295,10),
        @('HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile','SystemResponsiveness',0,20),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\Psched','NonBestEffortLimit',0,80),
        @('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\QoS','Do not use NLA',1,0),
        @('HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters','Size',1,1),
        @('HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management','LargeSystemCache',0,0),
        @('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters','MaxUserPort',65534),
        @('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters','TcpTimedWaitDelay',30)
    )
    AUTOTUNE = @(
        @('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters','DefaultTTL',64),
        @('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters','EnableTCPChimney',0),
        @('HKLM:\SOFTWARE\Microsoft\MSMQ\Parameters','TCPNoDelay',1)
    )
    NAGLE = ,@('HKLM:\SOFTWARE\Microsoft\MSMQ\Parameters','TCPNoDelay',1)
    DNSCLIENT = ,@('HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache','Start',3,2)
}

function Get-NagleAdapterChecks {
    $res = @()
    try {
        foreach ($adapter in @(Get-NetAdapter -ErrorAction Stop | Where-Object { $_.InterfaceGuid })) {
            $guid = ([string]$adapter.InterfaceGuid).Trim('{', '}')
            $key = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\{$guid}"
            $res += Get-RegCheckState -Path $key -Name 'TcpAckFrequency' -Expected 1
            $res += Get-RegCheckState -Path $key -Name 'TCPNoDelay' -Expected 1
            $res += Get-RegCheckState -Path $key -Name 'TcpDelAckTicks' -Expected 0
        }
    } catch { }
    return $res
}

function Get-AutoTuneChecks {
    $res = @()
    try {
        $t = Get-NetTCPSetting -SettingName Internet -ErrorAction Stop | Select-Object -First 1
        foreach ($m in @(
            @('AutoTuningLevelLocal','Normal',$null), @('ScalingHeuristics','Disabled','Disabled'),
            @('EcnCapability','Disabled','Disabled'), @('Timestamps','Disabled','Disabled'),
            @('MaxSynRetransmissions',2,2), @('NonSackRttResiliency','Disabled','Disabled'),
            @('InitialRto',2000,2000), @('MinRto',300,300), @('CongestionProvider','CTCP','CUBIC')
        )) {
            $actual = [string]$t.($m[0]); $exp = [string]$m[1]
            if ($actual -eq $exp) { $res += 'Match' }
            elseif ($null -ne $m[2] -and $actual -eq [string]$m[2]) { $res += 'Absent' }
            else { $res += 'PresentDifferent' }
        }
    } catch { }
    try {
        $o = Get-NetOffloadGlobalSetting -ErrorAction Stop | Select-Object -First 1
        foreach ($m in @(
            @('ReceiveSideScaling','Enabled',$null), @('ReceiveSegmentCoalescing','Enabled','Disabled'),
            @('Chimney','Disabled',$null)
        )) {
            $actual = [string]$o.($m[0]); $exp = [string]$m[1]
            if ($actual -eq $exp) { $res += 'Match' }
            elseif ($null -ne $m[2] -and $actual -eq [string]$m[2]) { $res += 'Absent' }
            else { $res += 'PresentDifferent' }
        }
    } catch { }
    try {
        foreach ($a in @(Get-NetAdapterChecksumOffload -ErrorAction Stop)) {
            $vals = @([string]$a.IpIPv4Enabled, [string]$a.TcpIPv4Enabled, [string]$a.TcpIPv6Enabled, [string]$a.UdpIPv4Enabled, [string]$a.UdpIPv6Enabled)
            if (@($vals | Where-Object { $_ -ne 'Disabled' }).Count -eq 0) { $res += 'Match' }
            elseif (@($vals | Where-Object { $_ -eq 'RxTxEnabled' }).Count -eq $vals.Count) { $res += 'Absent' }
            else { $res += 'PresentDifferent' }
        }
    } catch { }
    try {
        foreach ($a in @(Get-NetAdapterLso -ErrorAction Stop)) {
            if (-not $a.IPv4Enabled -and -not $a.IPv6Enabled) { $res += 'Match' }
            elseif ($a.IPv4Enabled -and $a.IPv6Enabled) { $res += 'Absent' }
            else { $res += 'PresentDifferent' }
        }
    } catch { }
    try {
        foreach ($a in @(Get-NetAdapter -ErrorAction Stop | Where-Object { $_.InterfaceGuid })) {
            foreach ($fam in @('IPv4','IPv6')) {
                $iface = $null
                try { $iface = Get-NetIPInterface -InterfaceIndex $a.ifIndex -AddressFamily $fam -ErrorAction Stop | Select-Object -First 1 } catch { }
                if ($null -eq $iface) { continue }
                $mtu = [uint32]$iface.NlMtu
                if ($mtu -lt 1500) { continue }
                if ($mtu -eq 1500) { $res += 'Match' } else { $res += 'PresentDifferent' }
            }
        }
    } catch { }
    $res += @(Get-NagleAdapterChecks)
    return $res
}

function Get-GamingNetChecks {
    $res = @()
    try {
        foreach ($a in @(Get-NetAdapter -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' })) {
            $p = Get-NetAdapterAdvancedProperty -Name ([string]$a.Name) -ErrorAction SilentlyContinue | Where-Object { $_.RegistryKeyword -eq '*InterruptModeration' } | Select-Object -First 1
            if ($null -eq $p) { continue }
            $v = @($p.RegistryValue) | Select-Object -First 1
            if ([string]$v -eq '0') { $res += 'Match' }
            elseif ([string]$v -eq '1') { $res += 'Absent' }
            else { $res += 'PresentDifferent' }
        }
    } catch { }
    return $res
}

function Get-IPv6BindChecks {
    $res = @()
    try {
        foreach ($b in @(Get-NetAdapterBinding -ComponentID ms_tcpip6 -ErrorAction Stop)) {
            if ($b.Enabled) { $res += 'Absent' } else { $res += 'Match' }
        }
    } catch { }
    return $res
}

function Get-InternetExtraChecks {
    param([string]$Id)
    switch ($Id) {
        'AUTOTUNE'   { return @(Get-AutoTuneChecks) }
        'NAGLE'      { return @(Get-NagleAdapterChecks) }
        'GAMING_NET' { return @(Get-GamingNetChecks) }
        'IPV6'       { return @(Get-IPv6BindChecks) }
    }
    return @()
}

function Get-InternetTweakStatus {
    param([string]$Id)
    if ($Id -eq 'NETRESET') { return @{ Key = 'Default'; Text = 'Azione singola (nessuno stato persistente)' } }
    $states = @()
    if ($InternetRegChecks.ContainsKey($Id)) {
        foreach ($c in $InternetRegChecks[$Id]) { $states += Get-RegCheckState -Path $c[0] -Name $c[1] -Expected $c[2] -Default $c[3] }
    }
    $states += @(Get-InternetExtraChecks $Id)
    $total = $states.Count
    if ($total -eq 0) { return @{ Key = 'Default'; Text = 'Nessun valore verificabile' } }
    $match = @($states | Where-Object { $_ -eq 'Match' }).Count
    $diff = @($states | Where-Object { $_ -eq 'PresentDifferent' }).Count
    if ($match -eq $total) { return @{ Key = 'Applied'; Text = "Applicato ($match/$total)" } }
    if ($match -gt 0) { return @{ Key = 'Partial'; Text = "Parziale ($match/$total)" } }
    if ($diff -gt 0) { return @{ Key = 'Custom'; Text = "Valori presenti ma diversi ($diff/$total)" } }
    return @{ Key = 'Default'; Text = "Default / non applicato (0/$total)" }
}

function Update-NetStatusDots {
    param([string[]]$OnlyIds = @())
    if ($null -eq $script:NetStatusDots) { return }
    foreach ($id in @($script:NetStatusDots.Keys)) {
        if ($OnlyIds.Count -gt 0 -and $OnlyIds -notcontains $id) { continue }
        $st = Get-InternetTweakStatus $id
        $dot = $script:NetStatusDots[$id]
        if ($null -ne $dot) {
            $dot.ForeColor = $RegStatusColors[$st.Key]
            if ($null -ne $script:RegTip) { $script:RegTip.SetToolTip($dot, $st.Text) }
        }
    }
}

$RegistryTweaks = @(
    # ── PERFORMANCE ──
    [PSCustomObject]@{ ID = "KERNEL";        Name = "Kernel Timer Resolution";          Cat = "PERFORMANCE"; Desc = "PRO:`n- Migliora la reattività generale del sistema.`n- Ottimizza i timer CPU (TSC).`nCONTRO:`n- Rischio minimo di instabilità su hardware particolari." }
    [PSCustomObject]@{ ID = "MULTITASKING";  Name = "Multitasking (Snap/Alt+Tab/Focus)";Cat = "PERFORMANCE"; Desc = "PRO:`n- Disabilita Snap Assist fastidioso.`n- Alt+Tab mostra solo finestre aperte, niente schede Edge.`n- Impedisce alle app in background di rubare il focus.`nCONTRO:`n- Perdi layout finestre intelligente di Windows 11." }
    [PSCustomObject]@{ ID = "RAM_SCHED";     Name = "RAM Cleaner Automatico";           Cat = "PERFORMANCE"; Desc = "PRO:`n- Crea task pianificato che svuota Working Set RAM ogni 5 min.`n- Mantiene il sistema reattivo liberando memoria.`nCONTRO:`n- Aggiunge un task pianificato al sistema." }
    [PSCustomObject]@{ ID = "ULTIMATE_PERF"; Name = "Piano Prestazioni Eccellenti";      Cat = "PERFORMANCE"; Desc = "PRO:`n- Piano energetico piu' aggressivo, elimina micro-latenze CPU.`n- Ideale per gaming, produzione audio/video.`nCONTRO:`n- Aumenta consumo energetico e calore." }
    # ── PRIVACY ──
    [PSCustomObject]@{ ID = "WINUPDATE";     Name = "Blocca Driver Windows Update";      Cat = "PRIVACY";     Desc = "PRO:`n- Windows Update scarica SOLO patch sicurezza e Defender.`n- Impedisce sovrascrittura driver (GPU, Audio) con versioni generiche.`nCONTRO:`n- Dovrai aggiornare driver manualmente." }
    [PSCustomObject]@{ ID = "WUDO";          Name = "Disattiva P2P Updates";             Cat = "PRIVACY";     Desc = "PRO:`n- Impedisce a Windows di usare la tua banda per inviare aggiornamenti ad altri PC.`n- Migliora stabilita' connessione e ping.`nCONTRO:`n- PC nella stessa LAN dovranno scaricare aggiornamenti singolarmente." }
    [PSCustomObject]@{ ID = "BINGSEARCH";    Name = "Disattiva Bing Search";             Cat = "PRIVACY";     Desc = "PRO:`n- Ricerca Start piu' veloce, solo file locali.`n- Aumenta privacy evitando invio ricerche a Microsoft.`nCONTRO:`n- Perdi ricerca web dal menu Start." }
    [PSCustomObject]@{ ID = "SUGGESTED_APPS";Name = "Disattiva App Suggerite/Annunci";   Cat = "PRIVACY";     Desc = "PRO:`n- Rimuove annunci, app suggerite e consigli da Start e altre aree.`n- Esperienza utente piu' pulita.`nCONTRO:`n- Nessuno di rilevante." }
    [PSCustomObject]@{ ID = "AI";            Name = "Disattiva AI/Copilot";              Cat = "PRIVACY";     Desc = "PRO:`n- Premi DETTAGLI: nel pannello a destra scegli singolarmente cosa disattivare con le caselle.`n- Copilot + rimozione app, Recall (rimozione ufficiale), Click to Do, agente AI Impostazioni, AI di Paint.`n- Solo metodi Microsoft ufficiali: nessuno script esterno e nessun file di sistema cancellato a mano.`nCONTRO:`n- Perdi le singole funzioni AI che scegli di disattivare (reversibile rimuovendo le policy)." }
    [PSCustomObject]@{ ID = "PRINTER";       Name = "Disabilita Servizio Stampa";        Cat = "PRIVACY";     Desc = "PRO:`n- Libera RAM e risorse CPU se non usi stampanti.`n- Chiude vulnerabilita' Spooler.`nCONTRO:`n- Impossibile stampare finche' il servizio non viene riattivato." }
    # ── GAMING ──
    [PSCustomObject]@{ ID = "GAMEBAR";       Name = "Disattiva Game Bar/DVR";            Cat = "GAMING";      Desc = "PRO:`n- Libera risorse se non registri clip di gioco.`n- Elimina popup 'Come vuoi aprire questo collegamento?' disabilitando i protocolli ms-gamebar e ms-gamingoverlay.`nCONTRO:`n- Rompe funzionalita' Xbox, invito amici e registrazione clip." }
    [PSCustomObject]@{ ID = "STICKYKEYS";    Name = "Disattiva Tasti Permanenti";         Cat = "GAMING";      Desc = "PRO:`n- Evita finestra 5xShift nei giochi FPS.`nCONTRO:`n- Rende piu' difficile attivazione accessibilità." }
    # ── WINDOWS 11 ──
    [PSCustomObject]@{ ID = "CLASSIC_CTX";   Name = "Menu Contestuale Classico";         Cat = "SISTEMA";  Desc = "PRO:`n- Mostra subito tutte le opzioni senza passaggio Mostra altre opzioni.`nCONTRO:`n- Perdi menu minimale di Windows 11." }
    [PSCustomObject]@{ ID = "CLASSIC_RIBBON";Name = "Ribbon Classico Esplora File";      Cat = "SISTEMA";  Desc = "PRO:`n- Ripristina barra multifunzione completa di Windows 10.`nCONTRO:`n- Perdi barra comandi semplificata di Windows 11." }
    [PSCustomObject]@{ ID = "BLOCK_EDGE";    Name = "Blocca Reinstallazione Edge";       Cat = "SISTEMA";  Desc = "PRO:`n- Impedisce a Windows Update di reinstallare Edge/Chat.`nCONTRO:`n- Nessuno se non usi browser Microsoft." }
    [PSCustomObject]@{ ID = "LOCKSCREEN_BLUR";Name = "Disattiva Sfocatura Blocco";       Cat = "SISTEMA";  Desc = "PRO:`n- Immagine sfondo login nitida.`n- Leggermente piu' veloce su PC datati.`nCONTRO:`n- Si perde effetto acrilico." }
    [PSCustomObject]@{ ID = "TASKBAR_SEC";   Name = "Secondi Orologio Taskbar";          Cat = "SISTEMA";  Desc = "PRO:`n- Visualizza ora con precisione al secondo.`nCONTRO:`n- Consumo CPU leggermente superiore." }
    [PSCustomObject]@{ ID = "INDEXING";      Name = "Disabilita Indicizzazione Windows Search"; Cat = "SISTEMA"; Desc = "PRO:`n- La ricerca funziona ancora, ma senza risultati indicizzati (senza I/O background in continuo).`nCONTRO:`n- Ricerca file piu' lenta su grandi quantita' di dati." }
    [PSCustomObject]@{ ID = "USB_STANDBY";   Name = "Disabilita USB Selective Suspend";         Cat = "SISTEMA"; Desc = "PRO:`n- Impedisce a Windows di sospendere singole porte USB per risparmio energia.`n- Utile per DAC audio, controller, tastiere meccaniche.`nCONTRO:`n- Leggero aumento consumi su portatili in batteria." }
    [PSCustomObject]@{ ID = "S3_SLEEP";      Name = "Forza Sleep S3 (tradizionale)";            Cat = "SISTEMA"; Desc = "PRO:`n- Torna al sleep S3 tradizionale, piu' stabile su alcuni hardware.`nCONTRO:`n- Funziona solo se UEFI/BIOS supporta S3; su PC moderni puo' essere ignorato." }
    [PSCustomObject]@{ ID = "HIDE_ONEDRIVE"; Name = "Nascondi OneDrive da Esplora File";        Cat = "SISTEMA"; Desc = "PRO:`n- Rimuove OneDrive da Esplora File e Questo PC senza disinstallarlo.`n- I file restano accessibili da %USERPROFILE%\OneDrive.`nCONTRO:`n- OneDrive va raggiunto manualmente tramite percorso cartella." }
    [PSCustomObject]@{ ID = "ANIMATIONS";    Name = "Disabilita Animazioni Non Essenziali";     Cat = "SISTEMA"; Desc = "PRO:`n- Disabilita fade/slide menu e animazioni minimize/maximize.`n- Migliora reattivita' percepita, specialmente su PC datati.`nCONTRO:`n- Interfaccia meno fluida esteticamente." }
    [PSCustomObject]@{ ID = "BYPASS_CHECK";  Name = "Bypass TPM/Secure Boot";            Cat = "SISTEMA";  Desc = "PRO:`n- Permette installazione Windows 11 su hardware non supportato.`nCONTRO:`n- Microsoft potrebbe negare aggiornamenti futuri." }
    # ── CPU ──
    [PSCustomObject]@{ ID = "INTEL_TSX";     Name = "Disabilita TSX (Intel)";            Cat = "CPU";         Desc = "PRO:`n- Aumenta sicurezza chiudendo vulnerabilità hardware.`n- Migliora stabilità in giochi/app.`nCONTRO:`n- Perde potenziale aumento prestazioni." }
    [PSCustomObject]@{ ID = "INTEL_BOOST";   Name = "Boost CPU Aggressivo (Intel)";      Cat = "CPU";         Desc = "PRO:`n- Gestione frequenza aggressiva, migliora reattività.`nCONTRO:`n- Leggero aumento consumi e temperature." }
    [PSCustomObject]@{ ID = "AMD_HPET";      Name = "Disabilita HPET (AMD)";             Cat = "CPU";         Desc = "PRO:`n- Forza timer TSC CPU, piu' veloce su Ryzen.`n- Riduce latenza in giochi.`nCONTRO:`n- Rari problemi di sincronizzazione." }
    [PSCustomObject]@{ ID = "AMD_CORE_PARK"; Name = "Core Parking Off (AMD)";            Cat = "CPU";         Desc = "PRO:`n- Mantiene tutti i core attivi, riduce micro-latenze.`nCONTRO:`n- Aumenta consumi e temperature a riposo." }
    [PSCustomObject]@{ ID = "UNLOADDLL";     Name = "Forza Unload DLL (RAM < 4GB)";      Cat = "CPU";         Desc = "PRO:`n- Forza rimozione DLL dalla RAM appena chiuse.`nCONTRO:`n- Rischioso: puo' causare rallentamenti e instabilita'." }
)

$lastCat = ""
$script:RegTip = New-Object System.Windows.Forms.ToolTip
foreach ($t in $RegistryTweaks) {
    if ($t.Cat -ne $lastCat) {
        $lastCat = $t.Cat
        $catRow = New-Object System.Windows.Forms.Panel; $catRow.Size = New-Object System.Drawing.Size(720, 30); $catRow.BackColor = $colorBg; $catRow.Margin = New-Object System.Windows.Forms.Padding(10, 10, 10, 0)
        $catLbl = New-Object System.Windows.Forms.Label; $catLbl.Text = "---  $($t.Cat)  ---"; $catLbl.ForeColor = [System.Drawing.Color]::DimGray; $catLbl.Font = New-Object System.Drawing.Font("Segoe UI", 8, [System.Drawing.FontStyle]::Bold); $catLbl.Location = New-Object System.Drawing.Point(20, 8); $catLbl.AutoSize = $true
        $catRow.Controls.Add($catLbl); $flowReg.Controls.Add($catRow)
    }
    $avail = Get-TweakAvailability $t.ID
    $row = New-Object System.Windows.Forms.Panel; $row.Size = New-Object System.Drawing.Size(720, 44); $row.BackColor = if ($avail) { $colorRow } else { [System.Drawing.Color]::FromArgb(18, 18, 18) }; $row.Margin = New-Object System.Windows.Forms.Padding(10, 2, 10, 2)
    $lbl = New-Object System.Windows.Forms.Label; $lbl.Text = $t.Name; $lbl.ForeColor = if ($avail) { $colorText } else { [System.Drawing.Color]::DimGray }; $lbl.Location = New-Object System.Drawing.Point(20, 14); $lbl.AutoSize = $true
    
    $btnD = New-Object System.Windows.Forms.Button; $btnD.Text = "DETTAGLI"; $btnD.Size = New-Object System.Drawing.Size(90, 30); $btnD.Location = New-Object System.Drawing.Point(430, 7); $btnD.FlatStyle = "Flat"; $btnD.ForeColor = $colorAccent; $btnD.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(60,60,60)
    if (-not $avail) { $btnD.Enabled = $false }
    $capturedT = $t

    $btnS = New-Object System.Windows.Forms.Button; $btnS.Size = New-Object System.Drawing.Size(110, 30); $btnS.Location = New-Object System.Drawing.Point(530, 7); $btnS.FlatStyle = "Flat"; $btnS.Tag = $t.ID
    if ($avail) {
        $btnS.Text = "seleziona"; $btnS.ForeColor = [System.Drawing.Color]::Gray; $btnS.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(60,60,60)
        $btnS.Add_Click({
            if ($this.Text -eq "seleziona") {
                $this.Text = "SELEZIONATO"; $this.ForeColor = [System.Drawing.Color]::SeaGreen; $this.FlatAppearance.BorderColor = [System.Drawing.Color]::SeaGreen; $GlobalState.SelectedRegistry.Add($capturedT)
            } else {
                $this.Text = "seleziona"; $this.ForeColor = [System.Drawing.Color]::Gray; $this.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(60,60,60); $GlobalState.SelectedRegistry.Remove($capturedT)
            }
            if ($capturedT.ID -eq "AI") { & $SyncAiOptions $true }
            Update-UIState ($applyPanelReg.Controls[0])
        }.GetNewClosure())
    } else {
        $incompat = "N/A"
        if ($t.ID -eq "UNLOADDLL") { $incompat = "Servono < 4GB RAM" }
        elseif ($t.ID -like "INTEL*") { $incompat = "Solo CPU Intel" }
        elseif ($t.ID -like "AMD*") { $incompat = "Solo CPU AMD" }
        elseif (-not $isWin11Reg) { $incompat = "Solo Win11" }
        $btnS.Text = $incompat; $btnS.Enabled = $false; $btnS.ForeColor = [System.Drawing.Color]::DimGray; $btnS.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(30,30,30)
    }
    
    if ($t.ID -eq "AI") {
        # Collega la riga AI alle caselle del pannello Dettagli (dettagli gia' creati sopra)
        $btnAiS = $btnS; $aiTweakObj = $t
        & $SyncAiOptions
        # $btnD.Tag resta $null: i cicli di completamento e "Seleziona consigliati" cercano solo $btnS.Tag (stringa ID)
        $btnD.Add_Click({ &$ToggleInfo $capturedT.Name $capturedT.Desc $true }.GetNewClosure())
    } else {
        $btnD.Add_Click({ &$ToggleInfo $capturedT.Name $capturedT.Desc $false }.GetNewClosure())
    }

    $dot = New-Object System.Windows.Forms.Label; $dot.Text = [string][char]0x25CF; $dot.AutoSize = $true; $dot.Font = New-Object System.Drawing.Font("Segoe UI", 13); $dot.ForeColor = $RegStatusColors.Default; $dot.Location = New-Object System.Drawing.Point(665, 11); $dot.BackColor = [System.Drawing.Color]::Transparent; $dot.Tag = $t.ID
    $script:RegTip.SetToolTip($dot, $t.ID)
    $script:RegStatusDots[$t.ID] = $dot
    $row.Controls.Add($lbl); $row.Controls.Add($btnD); $row.Controls.Add($btnS); $row.Controls.Add($dot); $flowReg.Controls.Add($row)
}
Update-RegStatusDots

# --- Pulsanti selezione in riga sopra il terminale (stile DEBLOAT/SOFTWARE) ---
$btnSelAllReg = New-Object System.Windows.Forms.Button; $btnSelAllReg.Text = "SELEZIONA TUTTO"; $btnSelAllReg.Location = New-Object System.Drawing.Point(15, 7); $btnSelAllReg.Size = New-Object System.Drawing.Size(140, 30); $btnSelAllReg.FlatStyle = "Flat"; $btnSelAllReg.ForeColor = $colorAccent; $btnSelAllReg.FlatAppearance.BorderColor = $colorAccent
$btnSelConsigliati = New-Object System.Windows.Forms.Button; $btnSelConsigliati.Text = "SELEZIONA CONSIGLIATI"; $btnSelConsigliati.Location = New-Object System.Drawing.Point(165, 7); $btnSelConsigliati.Size = New-Object System.Drawing.Size(160, 30); $btnSelConsigliati.FlatStyle = "Flat"; $btnSelConsigliati.ForeColor = $colorAccent; $btnSelConsigliati.FlatAppearance.BorderColor = $colorAccent
$btnDeselAllReg = New-Object System.Windows.Forms.Button; $btnDeselAllReg.Text = "DESELEZIONA TUTTO"; $btnDeselAllReg.Location = New-Object System.Drawing.Point(335, 7); $btnDeselAllReg.Size = New-Object System.Drawing.Size(140, 30); $btnDeselAllReg.FlatStyle = "Flat"; $btnDeselAllReg.ForeColor = [System.Drawing.Color]::Gray; $btnDeselAllReg.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(60,60,60)
$btnSelAllReg.Add_Click({
    foreach ($row in $flowReg.Controls) {
        if ($row -is [System.Windows.Forms.Panel]) {
            foreach ($ctrl in $row.Controls) {
                if ($ctrl -is [System.Windows.Forms.Button] -and $ctrl.Tag -and $ctrl.Enabled -and $ctrl.Text -eq "seleziona") { $ctrl.PerformClick() }
            }
        }
    }
})
$btnDeselAllReg.Add_Click({
    foreach ($row in $flowReg.Controls) {
        if ($row -is [System.Windows.Forms.Panel]) {
            foreach ($ctrl in $row.Controls) {
                if ($ctrl -is [System.Windows.Forms.Button] -and $ctrl.Tag -and $ctrl.Enabled -and $ctrl.Text -eq "SELEZIONATO") { $ctrl.PerformClick() }
            }
        }
    }
})
$ConsigliatiReg = @("KERNEL","MULTITASKING","RAM_SCHED","WINUPDATE","WUDO","BINGSEARCH","SUGGESTED_APPS","AI","PRINTER","STICKYKEYS","LOCKSCREEN_BLUR","TASKBAR_SEC","INDEXING","USB_STANDBY","ANIMATIONS")
$btnSelConsigliati.Add_Click({
    foreach ($row in $flowReg.Controls) {
        if ($row -is [System.Windows.Forms.Panel]) {
            foreach ($ctrl in $row.Controls) {
                if ($ctrl -is [System.Windows.Forms.Button] -and $ctrl.Tag) {
                    $id = $ctrl.Tag
                    if ($ConsigliatiReg -contains $id -and $ctrl.Text -eq "seleziona") {
                        $ctrl.Text = "SELEZIONATO"; $ctrl.ForeColor = [System.Drawing.Color]::SeaGreen; $ctrl.FlatAppearance.BorderColor = [System.Drawing.Color]::SeaGreen
                        $trovato = $false
                        foreach ($s in $GlobalState.SelectedRegistry) { if ($s.ID -eq $id) { $trovato = $true } }
                        if (-not $trovato) {
                            $t = $RegistryTweaks | Where-Object { $_.ID -eq $id }
                            if ($t) { $GlobalState.SelectedRegistry.Add($t) }
                        }
                        if ($id -eq "AI") { & $SyncAiOptions $true }
                    }
                }
            }
        }
    }
    Update-UIState ($applyPanelReg.Controls[0])
})
$applyPanelReg.Controls.Add($btnSelAllReg)
$applyPanelReg.Controls.Add($btnSelConsigliati)
$applyPanelReg.Controls.Add($btnDeselAllReg)
# Legenda stato tweak
$legendReg = New-Object System.Windows.Forms.FlowLayoutPanel; $legendReg.Dock = "Top"; $legendReg.Height = 26; $legendReg.BackColor = $colorBg; $legendReg.Padding = New-Object System.Windows.Forms.Padding(10, 4, 0, 0); $legendReg.WrapContents = $false
foreach ($lg in @(@('Applicato','Applied'), @('Parziale','Partial'), @('Default / non applicato','Default'), @('Valori diversi','Custom'))) {
    $ld = New-Object System.Windows.Forms.Label; $ld.Text = [string][char]0x25CF; $ld.AutoSize = $true; $ld.ForeColor = $RegStatusColors[$lg[1]]; $ld.Font = New-Object System.Drawing.Font("Segoe UI", 10); $ld.Margin = New-Object System.Windows.Forms.Padding(0, 0, 3, 0)
    $lt = New-Object System.Windows.Forms.Label; $lt.Text = $lg[0]; $lt.AutoSize = $true; $lt.ForeColor = [System.Drawing.Color]::Gray; $lt.Font = New-Object System.Drawing.Font("Segoe UI", 8); $lt.Margin = New-Object System.Windows.Forms.Padding(0, 3, 14, 0)
    $legendReg.Controls.Add($ld); $legendReg.Controls.Add($lt)
}
# WinForms fa il dock nell'ordine inverso di inserimento: Fill per primo, poi Bottom, poi Top
$tpReg.Controls.Add($applyPanelReg)
$tpReg.Controls.Add($logPanelReg)
$tpReg.Controls.Add($legendReg)

# --- PAGE INTERNET ---
$tpNet = New-Object System.Windows.Forms.TabPage; $tpNet.BackColor = $colorBg; $TabControl.TabPages.Add($tpNet) | Out-Null
$applyPanelNet = Create-RealApplyPanel "OTTIMIZZA CONNESSIONE" {
    param($btn)
    $selected = @($GlobalState.SelectedInternet)
    if ($selected.Count -eq 0) {
        $logBoxNet.AppendText("[--] Nessun tweak di rete selezionato.`r`n")
        $logBoxNet.ScrollToCaret()
        $btn.Enabled = $true; $btn.Text = $btn.Tag.OriginalText; $btn.BackColor = $colorAccent
        return $true
    }
    $ids = @($selected | ForEach-Object { $_.ID })
    $logBoxNet.AppendText("=== Applicazione tweak Internet: $($ids.Count) selezionati ===`r`n")
    $logBoxNet.ScrollToCaret()
    $netScript = Join-Path $PSScriptRoot "src\internet.ps1"
    $stamp = [guid]::NewGuid().ToString('N')
    $outFile = Join-Path $env:TEMP "boosterpro_net_$stamp.out.log"
    $errFile = Join-Path $env:TEMP "boosterpro_net_$stamp.err.log"
    $exitFile = Join-Path $env:TEMP "boosterpro_net_$stamp.exit.txt"
    $idsArg = "@(" + (($ids | ForEach-Object { "'$_'" }) -join ',') + ")"
    # Con -Redirect*, PS 5.1 chiude l'handle del Process: ExitCode resta null. Il finally scrive l'exit code reale su file.
    $cmd = "[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding(`$false); `$global:__bpNetErr = 0; try { & '$netScript' -Silent -ApplyOnly ${idsArg} *>&1 | ForEach-Object { [string]`$_ } } catch { Write-Output ('ERRORE FATALE: ' + `$_.Exception.Message); `$global:__bpNetErr = 1 } finally { `$ec = `$LASTEXITCODE; if (`$global:__bpNetErr) { `$ec = 1 }; if (`$null -eq `$ec) { `$ec = 0 }; [System.IO.File]::WriteAllText('$exitFile', [string]`$ec) }"
    $argList = "-NoProfile -ExecutionPolicy Bypass -Command `"$cmd`""
    try {
        $proc = Start-Process -FilePath "powershell.exe" -ArgumentList $argList -RedirectStandardOutput $outFile -RedirectStandardError $errFile -WindowStyle Hidden -PassThru -ErrorAction Stop
    } catch {
        $logBoxNet.AppendText("[ERRORE] Avvio internet.ps1 fallito: $($_.Exception.Message)`r`n")
        $logBoxNet.ScrollToCaret()
        $btn.Enabled = $true; $btn.Text = $btn.Tag.OriginalText; $btn.BackColor = $colorAccent
        return $true
    }

    # Timer piatto: stato in $timer.Tag, niente scriptblock annidati (perdono lo scope col GetNewClosure)
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 250
    $timer.Tag = @{ OutPos = 0L; ErrPos = 0L; ExitSeen = $false; Done = $false; ExitFile = $exitFile }
    $utf8Enc = New-Object System.Text.UTF8Encoding($false)
    $timer.Add_Tick({
        if ($timer.Tag.Done) { return }
        try {
            foreach ($item in @(@{ P = $outFile; K = 'OutPos' }, @{ P = $errFile; K = 'ErrPos' })) {
                if (-not (Test-Path $item.P)) { continue }
                $fs = $null; $sr = $null
                try {
                    $fs = New-Object System.IO.FileStream($item.P, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, ([System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete))
                    $pos = [long]$timer.Tag[$item.K]
                    if ($pos -gt $fs.Length) { $pos = 0L }
                    [void]$fs.Seek($pos, [System.IO.SeekOrigin]::Begin)
                    $sr = New-Object System.IO.StreamReader($fs, $utf8Enc, $false)
                    $txt = $sr.ReadToEnd()
                    $timer.Tag[$item.K] = $fs.Position
                    if ($txt) {
                        $logBoxNet.AppendText($txt)
                        $logBoxNet.SelectionStart = $logBoxNet.TextLength
                        $logBoxNet.ScrollToCaret()
                    }
                } catch {
                } finally {
                    if ($null -ne $sr) { $sr.Dispose() }
                    if ($null -ne $fs) { $fs.Dispose() }
                }
            }

            if ($proc.HasExited) {
                # Un tick extra per leggere le ultime righe scritte su disco
                if (-not $timer.Tag.ExitSeen) { $timer.Tag.ExitSeen = $true; return }
                $timer.Tag.Done = $true
                $timer.Stop()
                $code = -1
                try { if (Test-Path $timer.Tag.ExitFile) { $code = [int]((Get-Content $timer.Tag.ExitFile -Raw).Trim()) } } catch { $code = -1 }
                $logBoxNet.AppendText("=== Applicazione terminata (ExitCode: $code) ===`r`n")
                $logBoxNet.SelectionStart = $logBoxNet.TextLength
                $logBoxNet.ScrollToCaret()
                if ($code -eq 0) {
                    foreach($t in $selected) {
                        if ($GlobalState.AppliedInternet -notcontains $t.ID) { $GlobalState.AppliedInternet.Add($t.ID) }
                        [void]$GlobalState.SelectedInternet.Remove($t)
                    }
                    foreach($r in $flowNet.Controls) {
                        foreach($c in $r.Controls) {
                            if($c -is [System.Windows.Forms.Button] -and $ids -contains $c.Tag) {
                                $c.Enabled = $false; $c.Text = "SELEZIONATO"; $c.ForeColor = [System.Drawing.Color]::SeaGreen; $c.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(30, 60, 40)
                            }
                        }
                    }
                    $btn.Text = "COMPLETATO"; $btn.BackColor = [System.Drawing.Color]::FromArgb(40, 40, 40)
                    Update-NetStatusDots -OnlyIds $ids
                    Update-UIState $btn
                } else {
                    $btn.Enabled = $true; $btn.Text = $btn.Tag.OriginalText; $btn.BackColor = $colorAccent
                }
                Remove-Item $outFile, $errFile, $timer.Tag.ExitFile -Force -ErrorAction SilentlyContinue
                $timer.Dispose()
            }
        } catch {
            $timer.Tag.Done = $true
            $timer.Stop()
            $logBoxNet.AppendText("[ERRORE lettura log] $($_.Exception.Message)`r`n")
            $btn.Enabled = $true; $btn.Text = $btn.Tag.OriginalText; $btn.BackColor = $colorAccent
        }
    }.GetNewClosure())
    $timer.Start()
    return $true
}
$flowNet = New-Object System.Windows.Forms.FlowLayoutPanel; $flowNet.Dock = "Fill"; $flowNet.AutoScroll = $true; $tpNet.Controls.Add($flowNet)

$InternetTweaks = @(
    [PSCustomObject]@{ ID = "AUTOTUNE";  Name = "Ottimizzazione TCP/IP Completa"; Desc = "PRO:`n- TCP: AutoTuning normal, ScalingHeuristics/ECN/Timestamps/Chimney disabilitati, CTCP, RSS e RSC attivi.`n- Ritrasmissioni: Max SYN 2, NonSack off, Initial RTO 2000 ms, Min RTO 300 ms.`n- TTL 64, MTU 1500 su IPv4/IPv6, Checksum Offload e LSO disabilitati.`n- Nagle off su tutti gli adapter (TcpAckFrequency 1, TCPNoDelay 1, TcpDelAckTicks 0).`nCONTRO:`n- Serve riavvio per alcune voci; il reset degli adapter puo' causare una breve disconnessione." }
    [PSCustomObject]@{ ID = "SCALING";   Name = "Max Connessioni + Priorita'"; Desc = "PRO:`n- MaxConnectionsPerServer e MaxConnectionsPer1_0Server portati a 10 (explorer.exe/iexplore.exe).`n- Priorita ServiceProvider: Local 4, Hosts 5, DNS 6, NetBT 7.`nCONTRO:`n- Nessuno." }
    [PSCustomObject]@{ ID = "THROTTLING";Name = "Throttling + QoS + Memoria/Porte"; Desc = "PRO:`n- NetworkThrottlingIndex disabilitato (FFFFFFFF) e SystemResponsiveness 0.`n- QoS NonBestEffortLimit 0 (equivalente gpedit) e Do not use NLA 1.`n- LargeSystemCache 0, LanmanServer Size 1, MSMQ TCPNoDelay 1.`n- MaxUserPort 65534 e TcpTimedWaitDelay 30.`nCONTRO:`n- MaxUserPort e TcpTimedWaitDelay richiedono riavvio." }
    [PSCustomObject]@{ ID = "NETRESET";  Name = "Reset Stack TCP/IP";         Desc = "PRO:`n- Esegue winsock reset, IP reset, flushdns, renew.`n- Risolve molti problemi di connettivita' dopo le modifiche.`nCONTRO:`n- Richiede riavvio per completare il reset.`n- Disconnessione di rete momentanea." }
    [PSCustomObject]@{ ID = "NAGLE";      Name = "Disabilita Algoritmo di Nagle"; Desc = "PRO:`n- Per ogni adapter: TcpAckFrequency 1, TCPNoDelay 1, TcpDelAckTicks 0.`n- MSMQ TCPNoDelay 1: pacchetti TCP inviati subito, meno latenza.`n- Gia' incluso in AUTOTUNE.`nCONTRO:`n- Puo' aumentare leggermente il carico CPU su molti piccoli pacchetti." }
    [PSCustomObject]@{ ID = "GAMING_NET"; Name = "Rete Avanzata Gaming";          Desc = "PRO:`n- Disabilita Interrupt Moderation sugli adapter attivi per ridurre la latenza.`n- RSC resta invariato (gestito da AUTOTUNE): nessun conflitto.`nCONTRO:`n- Aumenta leggermente il carico CPU." }
    [PSCustomObject]@{ ID = "IPV6";       Name = "Disabilita IPv6";               Desc = "PRO:`n- Disabilita il binding IPv6 (ms_tcpip6) su tutti gli adapter.`n- Utile solo se la rete ha problemi con IPv6.`nCONTRO:`n- Soluzione temporanea, IPv6 e' il futuro; puo' rompere servizi moderni." }
    [PSCustomObject]@{ ID = "DNSCLIENT";  Name = "Client DNS (Manuale)";          Desc = "PRO:`n- Imposta il servizio Client DNS (Dnscache) su Manuale (Start=3), come da fix Microsoft Store.`nCONTRO:`n- Non e' disabilitato del tutto: il servizio parte su richiesta." }
)

foreach ($t in $InternetTweaks) {
    $row = New-Object System.Windows.Forms.Panel; $row.Size = New-Object System.Drawing.Size(720, 60); $row.BackColor = $colorRow; $row.Margin = New-Object System.Windows.Forms.Padding(10, 5, 10, 5)
    $lbl = New-Object System.Windows.Forms.Label; $lbl.Text = $t.Name; $lbl.ForeColor = $colorText; $lbl.Location = New-Object System.Drawing.Point(20, 20); $lbl.AutoSize = $true
    $btnD = New-Object System.Windows.Forms.Button; $btnD.Text = "DETTAGLI"; $btnD.Size = New-Object System.Drawing.Size(90, 32); $btnD.Location = New-Object System.Drawing.Point(430, 14); $btnD.FlatStyle = "Flat"; $btnD.ForeColor = $colorAccent; $btnD.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(60,60,60)
    $btnD.Add_Click({ & $ToggleInfo $t.Name $t.Desc $false }.GetNewClosure())
    $btn = New-Object System.Windows.Forms.Button; $btn.Text = "seleziona"; $btn.Size = New-Object System.Drawing.Size(110, 32); $btn.Location = New-Object System.Drawing.Point(530, 14); $btn.FlatStyle = "Flat"; $btn.Tag = $t.ID; $btn.ForeColor = [System.Drawing.Color]::Gray; $btn.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(60,60,60)
    $btn.Add_Click({
        if ($this.Text -eq "seleziona") {
            $this.Text = "SELEZIONATO"; $this.ForeColor = [System.Drawing.Color]::SeaGreen; $this.FlatAppearance.BorderColor = [System.Drawing.Color]::SeaGreen; $GlobalState.SelectedInternet.Add($t)
        } else {
            $this.Text = "seleziona"; $this.ForeColor = [System.Drawing.Color]::Gray; $this.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(60,60,60); [void]$GlobalState.SelectedInternet.Remove($t)
        }
        Update-UIState ($applyPanelNet.Controls[0])
    }.GetNewClosure())
    $dot = New-Object System.Windows.Forms.Label; $dot.Text = [string][char]0x25CF; $dot.AutoSize = $true; $dot.Font = New-Object System.Drawing.Font("Segoe UI", 13); $dot.ForeColor = $RegStatusColors.Default; $dot.Location = New-Object System.Drawing.Point(665, 11); $dot.BackColor = [System.Drawing.Color]::Transparent; $dot.Tag = $t.ID
    $script:RegTip.SetToolTip($dot, $t.ID)
    $script:NetStatusDots[$t.ID] = $dot
    $row.Controls.Add($lbl); $row.Controls.Add($btnD); $row.Controls.Add($btn); $row.Controls.Add($dot); $flowNet.Controls.Add($row)
}
Update-NetStatusDots

# --- Terminale/Log sezione INTERNET ---
$logPanelNet = New-Object System.Windows.Forms.Panel; $logPanelNet.Height = 150; $logPanelNet.Dock = "Bottom"; $logPanelNet.Padding = New-Object System.Windows.Forms.Padding(10, 5, 10, 5)
$logBoxNet = New-Object System.Windows.Forms.RichTextBox; $logBoxNet.Dock = "Fill"; $logBoxNet.BackColor = [System.Drawing.Color]::Black; $logBoxNet.ForeColor = [System.Drawing.Color]::LightGreen; $logBoxNet.ReadOnly = $true; $logBoxNet.Font = New-Object System.Drawing.Font("Consolas", 9); $logBoxNet.ScrollBars = "Vertical"
$logPanelNet.Controls.Add($logBoxNet)
# Legenda stato tweak
$legendNet = New-Object System.Windows.Forms.FlowLayoutPanel; $legendNet.Dock = "Top"; $legendNet.Height = 26; $legendNet.BackColor = $colorBg; $legendNet.Padding = New-Object System.Windows.Forms.Padding(10, 4, 0, 0); $legendNet.WrapContents = $false
foreach ($lg in @(@('Applicato','Applied'), @('Parziale','Partial'), @('Default / non applicato','Default'), @('Valori diversi','Custom'))) {
    $ld = New-Object System.Windows.Forms.Label; $ld.Text = [string][char]0x25CF; $ld.AutoSize = $true; $ld.ForeColor = $RegStatusColors[$lg[1]]; $ld.Font = New-Object System.Drawing.Font("Segoe UI", 10); $ld.Margin = New-Object System.Windows.Forms.Padding(0, 0, 3, 0)
    $lt = New-Object System.Windows.Forms.Label; $lt.Text = $lg[0]; $lt.AutoSize = $true; $lt.ForeColor = [System.Drawing.Color]::Gray; $lt.Font = New-Object System.Drawing.Font("Segoe UI", 8); $lt.Margin = New-Object System.Windows.Forms.Padding(0, 3, 14, 0)
    $legendNet.Controls.Add($ld); $legendNet.Controls.Add($lt)
}
$tpNet.Controls.Add($applyPanelNet)
$tpNet.Controls.Add($logPanelNet)
$tpNet.Controls.Add($legendNet)

# --- PAGE DEBLOAT ---
$tpDebloat = New-Object System.Windows.Forms.TabPage; $tpDebloat.BackColor = $colorBg; $TabControl.TabPages.Add($tpDebloat) | Out-Null

$supportsAllUsers = ([System.Environment]::OSVersion.Version.Build -ge 15063)

$bloatwareApps = [ordered]@{
    "Microsoft.BingNews*"                     = "Notizie Bing"
    "Microsoft.GetHelp*"                      = "Assistenza"
    "Microsoft.Getstarted*"                   = "Suggerimenti Windows"
    "Microsoft.MicrosoftSolitaireCollection*" = "Solitario"
    "Microsoft.WindowsFeedbackHub*"           = "Hub di Feedback"
    "Microsoft.WindowsMaps*"                  = "Mappe"
    "Microsoft.ZuneMusic*"                    = "Groove Musica"
    "Microsoft.ZuneVideo*"                    = "Film e TV"
    "Microsoft.People*"                       = "Persone"
    "Microsoft.549981C3F5F10*"                = "Cortana"
    "Microsoft.BingWeather*"                  = "Meteo Bing"
    "Microsoft.SkypeApp*"                     = "Skype"
    "Microsoft.YourPhone*"                    = "Phone Link (Win10)"
    "MicrosoftCorporationII.YourPhone*"       = "Phone Link (Win11)"
    "MicrosoftCorporationII.MicrosoftFamily*" = "Family Safety"
    "Microsoft.Clipchamp*"                    = "Clipchamp"
}
$usefulApps = [ordered]@{
    "Microsoft.MicrosoftStickyNotes*"      = "Sticky Notes"
    "Microsoft.WindowsAlarms*"             = "Sveglie e Orologio"
    "Microsoft.WindowsCamera*"             = "Fotocamera"
    "Microsoft.WindowsSoundRecorder*"      = "Registratore Suoni"
    "Microsoft.Todos*"                     = "Microsoft To Do"
    "Microsoft.OutlookForWindows*"         = "Outlook"
    "Microsoft.WindowsCommunicationsApps*" = "Posta e Calendario"
    "MicrosoftCorporationII.QuickAssist*"  = "Assistenza Rapida"
    "Microsoft.Xbox.TCUI*"                 = "Xbox TCUI"
    "Microsoft.XboxApp*"                   = "Xbox App (Win10)"
    "Microsoft.GamingApp*"                 = "Xbox App (Win11)"
    "Microsoft.XboxIdentityProvider*"      = "Xbox Identity Provider"
    "Microsoft.XboxSpeechToTextOverlay*"   = "Xbox Speech Overlay"
    "Microsoft.XboxGameOverlay*"           = "Xbox Game Overlay"
    "Microsoft.XboxGamingOverlay*"         = "Xbox Gaming Overlay"
}

function Add-RemoveApp {
    param($appId, $logBox)
    $packages = Get-AppxPackage -Name $appId -AllUsers -ErrorAction SilentlyContinue
    if (-not $packages) {
        $logBox.AppendText("[--] Non installata: $appId`r`n")
    } else {
        foreach ($package in $packages) {
            try {
                $manifestPath = Join-Path $package.InstallLocation 'AppxManifest.xml'
                if (Test-Path $manifestPath) {
                    [xml]$manifest = Get-Content -Path $manifestPath -ErrorAction SilentlyContinue
                    foreach ($application in $manifest.Package.Applications.Application) {
                        if ($application.Executable) {
                            $processName = [System.IO.Path]::GetFileNameWithoutExtension($application.Executable)
                            Get-Process -Name $processName -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
                        }
                    }
                }
            } catch {}
            $removed = $false
            if ($supportsAllUsers) {
                try { Remove-AppxPackage -Package $package.PackageFullName -AllUsers -ErrorAction Stop; $logBox.AppendText("[OK] Rimossa: $($package.Name)`r`n"); $removed = $true } catch {}
            }
            if (-not $removed) {
                try { Remove-AppxPackage -Package $package.PackageFullName -ErrorAction Stop; $logBox.AppendText("[OK] Rimossa: $($package.Name)`r`n"); $removed = $true } catch { $logBox.AppendText("[!!] Errore: $($package.Name)`r`n") }
            }
            $logBox.ScrollToCaret(); [System.Windows.Forms.Application]::DoEvents()
        }
    }
    $provisioned = Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like $appId }
    foreach ($prov in $provisioned) {
        try { Remove-AppxProvisionedPackage -Online -PackageName $prov.PackageName -ErrorAction Stop | Out-Null; $logBox.AppendText("[OK] Provisioned rimosso: $($prov.DisplayName)`r`n") } catch { $logBox.AppendText("[!!] Errore provisioned: $($prov.DisplayName)`r`n") }
        $logBox.ScrollToCaret(); [System.Windows.Forms.Application]::DoEvents()
    }
}

$installedPackages = Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name
function Test-AppInstalled($appId) { return [bool]($installedPackages -like $appId) }

# Build debloat UI
$debloatOuterPanel = New-Object System.Windows.Forms.Panel; $debloatOuterPanel.Dock = "Fill"; $debloatOuterPanel.Padding = New-Object System.Windows.Forms.Padding(0,0,0,0)
$tpDebloat.Controls.Add($debloatOuterPanel)

$nestedTab = New-Object System.Windows.Forms.TabControl; $nestedTab.Dock = "Fill"; $nestedTab.Font = New-Object System.Drawing.Font("Segoe UI", 9)
$debloatOuterPanel.Controls.Add($nestedTab)

$debloatListViews = @{}
$debloatStatus = @{}

function Build-DebloatListView ($parent, $appDict, $defChecked) {
    $tab = New-Object System.Windows.Forms.TabPage; $tab.Text = $parent; $tab.BackColor = $colorBg; $nestedTab.Controls.Add($tab)
    $lv = New-Object System.Windows.Forms.ListView; $lv.Dock = "Fill"; $lv.View = "Details"; $lv.CheckBoxes = $true; $lv.FullRowSelect = $true; $lv.BackColor = [System.Drawing.Color]::FromArgb(20, 20, 20); $lv.ForeColor = $colorText; $lv.BorderStyle = "None"
    $lv.Columns.Add("App", 250) | Out-Null; $lv.Columns.Add("ID Pacchetto", 280) | Out-Null; $lv.Columns.Add("Stato", 100) | Out-Null
    $status = @{}
    foreach ($key in $appDict.Keys) {
        $installed = Test-AppInstalled $key
        $status[$key] = $installed
        $item = New-Object System.Windows.Forms.ListViewItem($appDict[$key]); $item.SubItems.Add($key) | Out-Null
        if ($installed) { $item.SubItems.Add("Installata") | Out-Null; $item.Checked = $defChecked; $item.BackColor = [System.Drawing.Color]::FromArgb(20, 50, 20); $item.ForeColor = [System.Drawing.Color]::LightGreen }
        else { $item.SubItems.Add("Non installata") | Out-Null; $item.Checked = $false; $item.BackColor = [System.Drawing.Color]::FromArgb(35, 35, 35); $item.ForeColor = [System.Drawing.Color]::Gray }
        $item.Tag = $key; $lv.Items.Add($item) | Out-Null
    }
    $lv.Add_ItemCheck({
        param($s, $e)
        $clicked = $s.Items[$e.Index]
        if ($clicked.BackColor -eq [System.Drawing.Color]::FromArgb(35, 35, 35)) { $e.NewValue = [System.Windows.Forms.CheckState]::Unchecked }
    })
    $tab.Controls.Add($lv)
    return @{ListView = $lv; Status = $status}
}

$bloatResult = Build-DebloatListView "Bloatware Comune" $bloatwareApps $true
$usefulResult = Build-DebloatListView "App Potenzialmente Utili" $usefulApps $false
$win32Result = Build-DebloatListView "Win32 / Altro" @{"__Edge__"="Microsoft Edge  [richiede riavvio]"; "__OneDrive__"="Microsoft OneDrive"} $false

# --- Select/Deselect buttons + Log ---
$debloatBottomPanel = New-Object System.Windows.Forms.Panel; $debloatBottomPanel.Height = 200; $debloatBottomPanel.Dock = "Bottom"; $debloatBottomPanel.BackColor = $colorBg
$tpDebloat.Controls.Add($debloatBottomPanel)

$btnSelAll = New-Object System.Windows.Forms.Button; $btnSelAll.Text = "SELEZIONA TUTTO"; $btnSelAll.Location = New-Object System.Drawing.Point(15, 8); $btnSelAll.Size = New-Object System.Drawing.Size(140, 30); $btnSelAll.FlatStyle = "Flat"; $btnSelAll.ForeColor = $colorAccent; $btnSelAll.FlatAppearance.BorderColor = $colorAccent
$btnDeselAll = New-Object System.Windows.Forms.Button; $btnDeselAll.Text = "DESELEZIONA TUTTO"; $btnDeselAll.Location = New-Object System.Drawing.Point(165, 8); $btnDeselAll.Size = New-Object System.Drawing.Size(140, 30); $btnDeselAll.FlatStyle = "Flat"; $btnDeselAll.ForeColor = [System.Drawing.Color]::Gray; $btnDeselAll.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(60,60,60)

$debloatLog = New-Object System.Windows.Forms.RichTextBox; $debloatLog.Location = New-Object System.Drawing.Point(15, 45); $debloatLog.Size = New-Object System.Drawing.Size(720, 110); $debloatLog.ReadOnly = $true; $debloatLog.BackColor = [System.Drawing.Color]::Black; $debloatLog.ForeColor = [System.Drawing.Color]::LightGreen; $debloatLog.Font = New-Object System.Drawing.Font("Consolas", 9); $debloatLog.ScrollBars = "Vertical"

$btnApplyDebloat = New-Object System.Windows.Forms.Button; $btnApplyDebloat.Text = "RIMUOVI SELEZIONATE"; $btnApplyDebloat.Location = New-Object System.Drawing.Point(490, 8); $btnApplyDebloat.Size = New-Object System.Drawing.Size(245, 32); $btnApplyDebloat.FlatStyle = "Flat"; $btnApplyDebloat.BackColor = $colorAccent; $btnApplyDebloat.ForeColor = [System.Drawing.Color]::White; $btnApplyDebloat.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
$btnApplyDebloat.Add_Click({
    $btnApplyDebloat.Enabled = $false; $btnSelAll.Enabled = $false; $btnDeselAll.Enabled = $false
    $selectedBloat = @(); foreach($item in $bloatResult.ListView.Items) { if($item.Checked) { $selectedBloat += $item.Tag } }
    $selectedUseful = @(); foreach($item in $usefulResult.ListView.Items) { if($item.Checked) { $selectedUseful += $item.Tag } }
    $selectedWin32 = @(); foreach($item in $win32Result.ListView.Items) { if($item.Checked) { $selectedWin32 += $item } }
    $total = $selectedBloat.Count + $selectedUseful.Count + $selectedWin32.Count
    if ($total -eq 0) { [System.Windows.Forms.MessageBox]::Show("Nessuna app selezionata.", "Attenzione"); $btnApplyDebloat.Enabled = $true; $btnSelAll.Enabled = $true; $btnDeselAll.Enabled = $true; return }
    $debloatLog.AppendText("=== Inizio rimozione: $total app selezionate ===`r`n")
    [System.Windows.Forms.Application]::DoEvents()
    if ($selectedBloat.Count -gt 0) { $debloatLog.AppendText("`r`n--- Bloatware Comune ---`r`n"); foreach($id in $selectedBloat) { Add-RemoveApp -appId $id -logBox $debloatLog } }
    if ($selectedUseful.Count -gt 0) { $debloatLog.AppendText("`r`n--- App Potenzialmente Utili ---`r`n"); foreach($id in $selectedUseful) { Add-RemoveApp -appId $id -logBox $debloatLog } }
    # Telemetry tasks
    $debloatLog.AppendText("`r`n--- Disabilitazione task telemetria ---`r`n"); [System.Windows.Forms.Application]::DoEvents()
    $tasks = @("ProgramDataUpdater","Microsoft-Windows-DiskDiagnosticDataCollector","Microsoft-Windows-WER-Triggered","RegIdleBackup","DmClient","TileDataDownloader","RestartBPT","DownloadContentTask","AppIDManagement","Application Crash Telemetry","Autotune","AitAgent","XblGameSaveTask","StartupAppTask","WDI Run Downloader Task","WinSAT")
    foreach ($task in $tasks) { try { Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue | Disable-ScheduledTask -ErrorAction SilentlyContinue; $debloatLog.AppendText("[OK] Task disabilitato: $task`r`n") } catch { $debloatLog.AppendText("[--] Task non trovato: $task`r`n") }; $debloatLog.ScrollToCaret(); [System.Windows.Forms.Application]::DoEvents() }
    # Telemetry services
    $debloatLog.AppendText("`r`n--- Disabilitazione servizi telemetria ---`r`n"); [System.Windows.Forms.Application]::DoEvents()
    $services = @("diagnosticshub.standardcollector.service","DiagTrack","dmwappushservice")
    foreach ($svc in $services) { try { Set-Service -Name $svc -StartupType Disabled -ErrorAction Stop; Stop-Service -Name $svc -Force -ErrorAction SilentlyContinue; $debloatLog.AppendText("[OK] Servizio disabilitato: $svc`r`n") } catch { $debloatLog.AppendText("[--] Servizio non trovato: $svc`r`n") }; $debloatLog.ScrollToCaret(); [System.Windows.Forms.Application]::DoEvents() }
    # SysMain on SSD
    try { $systemDrive = Get-PhysicalDisk | Where-Object { $_.DeviceID -match (Get-Partition | Where-Object { $_.DriveLetter -eq 'C' }).DiskNumber }; if ($systemDrive.MediaType -eq 'SSD') { Set-Service -Name "SysMain" -StartupType Disabled -ErrorAction Stop; Stop-Service -Name "SysMain" -Force -ErrorAction SilentlyContinue; $debloatLog.AppendText("[OK] SysMain disabilitato (SSD rilevato).`r`n") } else { $debloatLog.AppendText("[--] SysMain mantenuto (HDD rilevato).`r`n") } } catch { $debloatLog.AppendText("[!!] Impossibile determinare tipo disco.`r`n") }; $debloatLog.ScrollToCaret(); [System.Windows.Forms.Application]::DoEvents()
    # fotoenable.reg
    $regFile = Join-Path $PSScriptRoot "src\fotoenable.reg"; if (Test-Path $regFile) { try { reg.exe import $regFile 2>&1 | Out-Null; $debloatLog.AppendText("[OK] fotoenable.reg importato.`r`n") } catch { $debloatLog.AppendText("[!!] Errore fotoenable.reg`r`n") } }
    # Win32 removals
    foreach ($win32Item in $selectedWin32) {
        switch ($win32Item.Tag) {
            "__OneDrive__" {
                $debloatLog.AppendText("`r`n--- Rimozione OneDrive ---`r`n"); [System.Windows.Forms.Application]::DoEvents()
                try { Stop-Process -Name "OneDrive" -Force -ErrorAction SilentlyContinue; $setup64 = "$env:SystemRoot\SysWOW64\OneDriveSetup.exe"; $setup32 = "$env:SystemRoot\System32\OneDriveSetup.exe"; if (Test-Path $setup64) { Start-Process -FilePath $setup64 -ArgumentList "/uninstall /silent" -Wait; $debloatLog.AppendText("[OK] OneDrive rimosso.`r`n") } elseif (Test-Path $setup32) { Start-Process -FilePath $setup32 -ArgumentList "/uninstall /silent" -Wait; $debloatLog.AppendText("[OK] OneDrive rimosso.`r`n") } else { $debloatLog.AppendText("[--] OneDriveSetup.exe non trovato.`r`n") }; Start-Sleep -Seconds 2; Stop-Process -Name "OneDrive" -Force -ErrorAction SilentlyContinue; Remove-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run" -Name "OneDrive" -ErrorAction SilentlyContinue -Force; Remove-Item -Path "Registry::HKEY_CLASSES_ROOT\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}" -Recurse -ErrorAction SilentlyContinue -Force; Remove-Item -Path "Registry::HKEY_CLASSES_ROOT\Wow6432Node\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}" -Recurse -ErrorAction SilentlyContinue -Force; "$env:USERPROFILE\OneDrive","$env:LOCALAPPDATA\Microsoft\OneDrive","$env:PROGRAMDATA\Microsoft OneDrive","C:\OneDriveTemp" | ForEach-Object { if (Test-Path $_) { Remove-Item -Path $_ -Recurse -Force -ErrorAction SilentlyContinue } } } catch { $debloatLog.AppendText("[!!] Errore OneDrive: $_`r`n") }; $debloatLog.ScrollToCaret(); [System.Windows.Forms.Application]::DoEvents()
            }
            "__Edge__" {
                $debloatLog.AppendText("`r`n--- Rimozione Microsoft Edge ---`r`n"); [System.Windows.Forms.Application]::DoEvents()
                try { $edgeSetup = Get-ChildItem "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\*\Installer\setup.exe" -ErrorAction SilentlyContinue | Select-Object -Last 1; if ($edgeSetup) { Stop-Process -Name "msedge" -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 2; Start-Process -FilePath $edgeSetup.FullName -ArgumentList "--uninstall --system-level --verbose-logging --force-uninstall" -Wait; $debloatLog.AppendText("[OK] Edge rimosso. Riavvio necessario.`r`n") } else { $debloatLog.AppendText("[--] Setup Edge non trovato.`r`n") } } catch { $debloatLog.AppendText("[!!] Errore Edge: $_`r`n") }; $debloatLog.ScrollToCaret(); [System.Windows.Forms.Application]::DoEvents()
            }
        }
    }
    $debloatLog.AppendText("`r`n=== Completato. Riavvio Esplora File... ===`r`n"); $debloatLog.ScrollToCaret(); [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Seconds 1; Stop-Process -Name "explorer" -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 1; Start-Process "explorer.exe"
    $btnApplyDebloat.Text = "COMPLETATO"; $btnApplyDebloat.BackColor = [System.Drawing.Color]::FromArgb(40,40,40)
})
$debloatBottomPanel.Controls.Add($btnSelAll); $debloatBottomPanel.Controls.Add($btnDeselAll); $debloatBottomPanel.Controls.Add($debloatLog); $debloatBottomPanel.Controls.Add($btnApplyDebloat)

# Utility Edge/WebView2 (spostate da INTERNET: non sono tweak di rete)
$lblUtilEdge = New-Object System.Windows.Forms.Label; $lblUtilEdge.Text = "EDGE / WEBVIEW2:"; $lblUtilEdge.Location = New-Object System.Drawing.Point(15, 166); $lblUtilEdge.AutoSize = $true; $lblUtilEdge.ForeColor = [System.Drawing.Color]::Gray; $lblUtilEdge.Font = New-Object System.Drawing.Font("Segoe UI", 8, [System.Drawing.FontStyle]::Bold)
$debloatBottomPanel.Controls.Add($lblUtilEdge)
$edgeUtils = @(
    @{ Text = "OTTIMIZZA EDGE"; File = "Ottimizza_edge.ps1"; X = 145 },
    @{ Text = "OTTIMIZZA WEBVIEW2"; File = "webview_opt.ps1"; X = 328 },
    @{ Text = "PULISCI CACHE WEBVIEW2"; File = "Pulisci_chache_webview.ps1"; X = 511 }
)
foreach ($u in $edgeUtils) {
    $b = New-Object System.Windows.Forms.Button; $b.Text = $u.Text; $b.Location = New-Object System.Drawing.Point($u.X, 161); $b.Size = New-Object System.Drawing.Size(175, 28); $b.FlatStyle = "Flat"; $b.ForeColor = $colorText; $b.FlatAppearance.BorderColor = $colorAccent
    $b.Tag = Join-Path $PSScriptRoot ("src\" + $u.File)
    $b.Add_Click({
        $debloatLog.AppendText("[*] Avvio $($this.Text)...`r`n"); $debloatLog.ScrollToCaret()
        Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$($this.Tag)`"" -WindowStyle Hidden
    })
    $debloatBottomPanel.Controls.Add($b)
}

$btnSelAll.Add_Click({
    $activeTab = $nestedTab.SelectedTab
    $result = if ($activeTab -eq $nestedTab.TabPages[0]) { $bloatResult } elseif ($activeTab -eq $nestedTab.TabPages[1]) { $usefulResult } else { $win32Result }
    foreach ($item in $result.ListView.Items) { if ($item.ForeColor -ne [System.Drawing.Color]::Gray) { $item.Checked = $true } }
})
$btnDeselAll.Add_Click({
    $activeTab = $nestedTab.SelectedTab
    $result = if ($activeTab -eq $nestedTab.TabPages[0]) { $bloatResult } elseif ($activeTab -eq $nestedTab.TabPages[1]) { $usefulResult } else { $win32Result }
    foreach ($item in $result.ListView.Items) { $item.Checked = $false }
})

# --- PAGE SOFTWARE ---
$tpSoft = New-Object System.Windows.Forms.TabPage; $tpSoft.BackColor = $colorBg; $TabControl.TabPages.Add($tpSoft) | Out-Null

$softOuterPanel = New-Object System.Windows.Forms.Panel; $softOuterPanel.Dock = "Fill"; $softOuterPanel.Padding = New-Object System.Windows.Forms.Padding(0,0,0,0)
$tpSoft.Controls.Add($softOuterPanel)

$softTab = New-Object System.Windows.Forms.TabControl; $softTab.Dock = "Fill"; $softTab.Font = New-Object System.Drawing.Font("Segoe UI", 9)
$softOuterPanel.Controls.Add($softTab)

$microsoftApps = [ordered]@{
    "9WZDNCRFHVFW" = "Notizie Bing"
    "9PKDZBMV1H3T" = "Assistenza (Get Help)"
    "9MSPC6MP8FM4" = "Microsoft Solitario"
    "9NBLGGH4R32N" = "Hub di Feedback"
    "9WZDNCRDTBVB" = "Mappe"
    "9WZDNCRFJ3PT" = "Media Player (ex Groove)"
    "9WZDNCRFJ3P2" = "Film e TV"
    "9NMPJ99VJBWV" = "Phone Link"
    "9WZDNCRFJ3Q2" = "Meteo"
    "9WZDNCRFHVQM" = "Posta e Calendario"
    "9NBLGGH4QGHW" = "Sticky Notes"
    "9WZDNCRFJ3PR" = "Sveglie e Orologio"
    "9WZDNCRFJBBG" = "Fotocamera"
    "9WZDNCRFHWKN" = "Registratore Vocale"
    "9NBLGGH5R558" = "Microsoft To Do"
    "9WZDNCRFJBMP" = "Microsoft Teams"
    "9P7BP5VNWKX5" = "Assistenza Rapida"
    "9MV0B5HZVK9Z" = "Xbox App"
    "9NZKPSTSNW4P" = "Xbox Game Bar"
    "9P1J8S7CCWWT" = "Clipchamp"
}
$thirdPartyApps = [ordered]@{
    "Mozilla.Firefox"                  = "Firefox"
    "Brave.Brave"                      = "Brave Browser"
    "Google.Chrome"                    = "Google Chrome"
    "Cloudflare.Warp"                  = "Cloudflare Warp"
    "Spotify.Spotify"                  = "Spotify"
    "VideoLAN.VLC"                     = "VLC Media Player"
    "AtomixProductions.VirtualDJ"      = "VirtualDJ"
    "9N0866FS04W8"                     = "Dolby Access"
    "Telegram.TelegramDesktop"         = "Telegram"
    "9NKSQGP7F2NH"                     = "WhatsApp"
    "Discord.Discord"                  = "Discord"
    "Ubisoft.Connect"                  = "Ubisoft Connect"
    "ElectronicArts.EADesktop"         = "EA App"
    "Valve.Steam"                      = "Steam"
    "EpicGames.EpicGamesLauncher"      = "Epic Games Launcher"
    "Moonsworth.LunarClient"           = "Lunar Client"
    "Modrinth.ModrinthApp"             = "Modrinth App"
    "LizardByte.Sunshine"              = "Sunshine"
    "ShaulEizikovich.vJoyDeviceDriver" = "vJoy Driver"
    "Tailscale.Tailscale"              = "Tailscale"
    "OBSProject.OBSStudio"             = "OBS Studio"
    "Notepad++.Notepad++"              = "Notepad++"
    "Microsoft.VisualStudioCode"       = "Visual Studio Code"
    "Rufus.Rufus"                      = "Rufus"
    "7zip.7zip"                        = "7-Zip"
    "RARLab.WinRAR"                    = "WinRAR"
    "Rem0o.FanControl"                 = "FanControl"
    "Microsoft.PowerToys"              = "PowerToys"
    "winaero.tweaker"                  = "Winaero Tweaker"
    "Klocman.BulkCrapUninstaller"      = "Bulk Crap Uninstaller"
    "XPFFTQ032PTPHF"                   = "UniGetUI"
    "Oracle.VirtualBox"                = "VirtualBox"
}

# Check winget for installed status
$wingetRaw = try { & winget list --accept-source-agreements 2>&1 | Out-String } catch { "" }
$softStatus = @{}
$allSoftApps = @{}
foreach ($k in $microsoftApps.Keys)  { $allSoftApps[$k] = $microsoftApps[$k] }
foreach ($k in $thirdPartyApps.Keys) { $allSoftApps[$k] = $thirdPartyApps[$k] }
foreach ($key in $allSoftApps.Keys) {
    $idMatch   = $wingetRaw -match [regex]::Escape($key)
    $nameMatch = $wingetRaw -match [regex]::Escape($allSoftApps[$key])
    $softStatus[$key] = ($idMatch -or $nameMatch)
}

$colorAvail    = [System.Drawing.Color]::FromArgb(25, 25, 25)
$colorAvailFg  = $colorText
$colorInst     = [System.Drawing.Color]::FromArgb(20, 50, 20)
$colorInstFg   = [System.Drawing.Color]::LightGreen
$colorUnavail  = [System.Drawing.Color]::FromArgb(35, 35, 35)
$colorUnavailFg= [System.Drawing.Color]::Gray

function Build-SoftListView($parent, $appDict, $infoText) {
    $tab = New-Object System.Windows.Forms.TabPage; $tab.Text = $parent; $tab.BackColor = $colorBg; $softTab.Controls.Add($tab)
    $lv = New-Object System.Windows.Forms.ListView; $lv.Dock = "Fill"; $lv.View = "Details"; $lv.CheckBoxes = $true; $lv.FullRowSelect = $true; $lv.BackColor = [System.Drawing.Color]::FromArgb(20, 20, 20); $lv.ForeColor = $colorText; $lv.BorderStyle = "None"
    $lv.Columns.Add("App", 250) | Out-Null; $lv.Columns.Add("ID", 280) | Out-Null; $lv.Columns.Add("Stato", 100) | Out-Null
    foreach ($key in $appDict.Keys) {
        $installed = $softStatus[$key]
        $item = New-Object System.Windows.Forms.ListViewItem($appDict[$key]); $item.SubItems.Add($key) | Out-Null
        if ($installed) { $item.SubItems.Add("Installata") | Out-Null; $item.BackColor = $colorInst; $item.ForeColor = $colorInstFg }
        else { $item.SubItems.Add("Non installata") | Out-Null; $item.BackColor = $colorAvail; $item.ForeColor = $colorAvailFg }
        $item.Tag = $key; $lv.Items.Add($item) | Out-Null
    }
    $lv.Add_ItemCheck({ param($s,$e) if ($s.Items[$e.Index].BackColor -eq $colorInst) { $e.NewValue = [System.Windows.Forms.CheckState]::Unchecked } })
    $tab.Controls.Add($lv)
    return $lv
}
$lvMicrosoft = Build-SoftListView "App Microsoft" $microsoftApps "App Microsoft preinstallate o rimosse da debloat."
$lvThirdParty = Build-SoftListView "Terze Parti" $thirdPartyApps "App di terze parti installabili tramite winget."

# Bottom panel: select/deselect + log + apply
$softBottom = New-Object System.Windows.Forms.Panel; $softBottom.Height = 200; $softBottom.Dock = "Bottom"; $softBottom.BackColor = $colorBg; $tpSoft.Controls.Add($softBottom)

$btnSoftSelAll = New-Object System.Windows.Forms.Button; $btnSoftSelAll.Text = "SELEZIONA TUTTO"; $btnSoftSelAll.Location = New-Object System.Drawing.Point(15, 8); $btnSoftSelAll.Size = New-Object System.Drawing.Size(140, 30); $btnSoftSelAll.FlatStyle = "Flat"; $btnSoftSelAll.ForeColor = $colorAccent; $btnSoftSelAll.FlatAppearance.BorderColor = $colorAccent
$btnSoftDeselAll = New-Object System.Windows.Forms.Button; $btnSoftDeselAll.Text = "DESELEZIONA TUTTO"; $btnSoftDeselAll.Location = New-Object System.Drawing.Point(165, 8); $btnSoftDeselAll.Size = New-Object System.Drawing.Size(140, 30); $btnSoftDeselAll.FlatStyle = "Flat"; $btnSoftDeselAll.ForeColor = [System.Drawing.Color]::Gray; $btnSoftDeselAll.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(60,60,60)

$softLog = New-Object System.Windows.Forms.RichTextBox; $softLog.Location = New-Object System.Drawing.Point(15, 45); $softLog.Size = New-Object System.Drawing.Size(720, 110); $softLog.ReadOnly = $true; $softLog.BackColor = [System.Drawing.Color]::Black; $softLog.ForeColor = [System.Drawing.Color]::LightGreen; $softLog.Font = New-Object System.Drawing.Font("Consolas", 9); $softLog.ScrollBars = "Vertical"

$btnApplySoft = New-Object System.Windows.Forms.Button; $btnApplySoft.Text = "INSTALLA SELEZIONATE"; $btnApplySoft.Location = New-Object System.Drawing.Point(490, 8); $btnApplySoft.Size = New-Object System.Drawing.Size(245, 32); $btnApplySoft.FlatStyle = "Flat"; $btnApplySoft.BackColor = $colorAccent; $btnApplySoft.ForeColor = [System.Drawing.Color]::White; $btnApplySoft.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
$btnApplySoft.Add_Click({
    $btnApplySoft.Enabled = $false; $btnSoftSelAll.Enabled = $false; $btnSoftDeselAll.Enabled = $false
    $ids = @()
    foreach ($item in $lvMicrosoft.Items) { if ($item.Checked) { $ids += $item.Tag } }
    foreach ($item in $lvThirdParty.Items) { if ($item.Checked) { $ids += $item.Tag } }
    if ($ids.Count -eq 0) { [System.Windows.Forms.MessageBox]::Show("Nessuna app selezionata.", "Attenzione"); $btnApplySoft.Enabled = $true; $btnSoftSelAll.Enabled = $true; $btnSoftDeselAll.Enabled = $true; return }
    $softLog.AppendText("=== Inizio installazione: $($ids.Count) app selezionate ===`r`n"); [System.Windows.Forms.Application]::DoEvents()
    $installScript = Join-Path $PSScriptRoot "src\installer.ps1"
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$installScript`" -Silent -ApplyOnly @($($ids -join ','))"
    Start-Process -FilePath "powershell.exe" -ArgumentList $argList -Verb RunAs -Wait -WindowStyle Hidden
    $softLog.AppendText("=== Installazione completata. ===`r`n"); $softLog.ScrollToCaret()
    foreach ($item in $lvMicrosoft.Items) { if ($item.Checked) { $item.Checked = $false; if ($item.BackColor -ne $colorInst) { $item.BackColor = $colorInst; $item.ForeColor = $colorInstFg; $item.SubItems[2].Text = "Installata" } } }
    foreach ($item in $lvThirdParty.Items) { if ($item.Checked) { $item.Checked = $false; if ($item.BackColor -ne $colorInst) { $item.BackColor = $colorInst; $item.ForeColor = $colorInstFg; $item.SubItems[2].Text = "Installata" } } }
    $btnApplySoft.Text = "COMPLETATO"; $btnApplySoft.BackColor = [System.Drawing.Color]::FromArgb(40,40,40)
})
$softBottom.Controls.Add($btnSoftSelAll); $softBottom.Controls.Add($btnSoftDeselAll); $softBottom.Controls.Add($softLog); $softBottom.Controls.Add($btnApplySoft)

$btnSoftSelAll.Add_Click({
    $activeTab = $softTab.SelectedTab
    $lv = if ($activeTab -eq $softTab.TabPages[0]) { $lvMicrosoft } else { $lvThirdParty }
    foreach ($item in $lv.Items) { if ($item.BackColor -ne $colorInst) { $item.Checked = $true } }
})
$btnSoftDeselAll.Add_Click({
    $activeTab = $softTab.SelectedTab
    $lv = if ($activeTab -eq $softTab.TabPages[0]) { $lvMicrosoft } else { $lvThirdParty }
    foreach ($item in $lv.Items) { $item.Checked = $false }
})


# ===================================================================
# === 5. NAV BUTTONS ===
# ===================================================================
Add-NavBtn "REGISTRO" 0
Add-NavBtn "INTERNET" 1
Add-NavBtn "DEBLOAT" 2
Add-NavBtn "SOFTWARE" 3

$PanelSide.Controls[1].PerformClick() # Avvio su Registro
[void]$Form.ShowDialog()
