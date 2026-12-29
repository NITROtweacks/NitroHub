@echo off
title BoosterPRO - Avvio GUI / noGUI
color 0A

setlocal

:: 1. Porta la working directory nella cartella di questo script
cd /d "%~dp0"

:: 2. Sblocca tutti gli script (rimuove Mark of the Web)
powershell -NoProfile -Command "Get-ChildItem '%~dp0' -Filter '*.ps1' -Recurse | Unblock-File -ErrorAction SilentlyContinue" >nul
powershell -NoProfile -Command "Get-ChildItem '%~dp0' -Filter '*.bat' -Recurse | Unblock-File -ErrorAction SilentlyContinue" >nul

:: 3. Richiesta privilegi di amministratore (necessari a GUI e noGUI)
net session >nul 2>&1
if %errorLevel% == 0 (
    echo [OK] Permessi di amministratore confermati.
) else (
    echo [*] Richiesta permessi di amministratore in corso...
    powershell -Command "Start-Process '%~f0' -Verb RunAs"
    exit /b
)

:: 4. Imposta PowerShell come programma predefinito per i file .ps1 (utente corrente)
reg add "HKCU\Software\Classes\.ps1" /ve /d "Microsoft.PowerShellScript.1" /f >nul 2>&1
reg add "HKCU\Software\Classes\Microsoft.PowerShellScript.1\shell\open\command" /ve /d """%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"" -File ""%%1"" %%*""" /f >nul 2>&1
reg delete "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.ps1\UserChoice" /f >nul 2>&1
echo [OK] File .ps1 associati a PowerShell.

:: 5. Menu scelta modalita'
echo.
echo ========================================
echo   BoosterPRO - scegli la modalita'
echo ========================================
echo [1] GUI   - Interfaccia grafica (BoosterPRO Hub)
echo [2] noGUI - Da riga di comando (reg.ps1)
echo.
choice /C 12 /M "Seleziona [1] GUI o [2] noGUI: "
if %errorlevel%==1 goto gui
if %errorlevel%==2 goto nogui

:gui
echo [*] Avvio interfaccia grafica...
powershell -NoProfile -ExecutionPolicy Bypass -File ".\BoosterPRO_Start.ps1"
goto fine

:nogui
echo [*] Avvio modalita' noGUI (reg.ps1)...
echo.
choice /C YN /M "Applicare TUTTI i tweak in silenzio? (S=Si / N=Menu interattivo): "
if %errorlevel%==1 (
    powershell -NoProfile -ExecutionPolicy Bypass -File ".\reg.ps1" -Silent
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -File ".\reg.ps1"
)
goto fine

:fine
echo.
echo [!] Operazione terminata. Premi un tasto per uscire.
pause >nul
