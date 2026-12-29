#Requires -RunAsAdministrator
param([switch]$Silent, [string[]]$ApplyOnly = @())

$ErrorActionPreference = 'Continue'

function Invoke-NativeStep {
    param([string]$Description, [string]$FilePath, [string[]]$Arguments)
    try {
        & $FilePath @Arguments | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-Warning "$Description failed (exit code $LASTEXITCODE)." }
    } catch {
        Write-Warning "$Description failed: $($_.Exception.Message)"
    }
}

function Invoke-SafeStep {
    param([string]$Description, [scriptblock]$Action)
    try { & $Action } catch { Write-Warning "$Description failed: $($_.Exception.Message)" }
}

# Keep lower-MTU interfaces (PPPoE/VPN) untouched and do nothing if already 1500.
function Set-AdapterMtu {
    param($Adapter)
    $name = [string]$Adapter.Name
    $ifIndex = $Adapter.ifIndex
    foreach ($family in @("IPv4", "IPv6")) {
        $iface = $null
        try { $iface = Get-NetIPInterface -InterfaceIndex $ifIndex -AddressFamily $family -ErrorAction Stop | Select-Object -First 1 } catch { }
        if ($null -eq $iface) { continue }
        $mtu = [uint32]$iface.NlMtu
        if ($mtu -lt 1500) {
            Write-Warning "MTU $family $name skipped: current MTU $mtu is below 1500."
            continue
        }
        if ($mtu -eq 1500) { continue }
        Invoke-NativeStep "MTU $family $name" "netsh.exe" @("interface", $family.ToLowerInvariant(), "set", "subinterface", $name, "mtu=1500", "store=persistent")
    }
}

function Set-RegDword {
    param([string]$Path, [string]$Name, [string]$Value)
    Invoke-NativeStep -Description "Registry $Name" -FilePath "reg.exe" -Arguments @("add", $Path, "/v", $Name, "/t", "REG_DWORD", "/d", $Value, "/f")
}

function Set-NagleInterface {
    param($Adapter)
    $guid = ([string]$Adapter.InterfaceGuid).Trim('{', '}')
    $ifKey = "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\{" + $guid + "}"
    Set-RegDword $ifKey "TcpAckFrequency" "1"
    Set-RegDword $ifKey "TCPNoDelay" "1"
    Set-RegDword $ifKey "TcpDelAckTicks" "0"
}

# Accepts both real arrays and the literal "@(A, B)" string that -File passes.
function ConvertTo-InternetIdList {
    param($Items)
    $result = New-Object System.Collections.Generic.List[string]
    foreach ($item in @($Items)) {
        if ($null -eq $item) { continue }
        foreach ($part in ([string]$item -split ',')) {
            $id = [regex]::Replace($part, '[@()''"\s]', '').ToUpperInvariant()
            if ($id -and -not $result.Contains($id)) { [void]$result.Add($id) }
        }
    }
    return $result.ToArray()
}

function Get-TargetAdapters {
    try {
        return @(Get-NetAdapter -ErrorAction Stop | Where-Object { $_.InterfaceGuid })
    } catch {
        Write-Warning "Get-NetAdapter failed: $($_.Exception.Message)"
        return @()
    }
}

function Invoke-ScalingTweaks {
    Write-Host "Set browser connection limits and priorities"
    Set-RegDword "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Internet Explorer\MAIN\FeatureControl\FEATURE_MAXCONNECTIONSPER1_0SERVER" "explorer.exe" "10"
    Set-RegDword "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Internet Explorer\MAIN\FeatureControl\FEATURE_MAXCONNECTIONSPER1_0SERVER" "iexplore.exe" "10"
    Set-RegDword "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Internet Explorer\MAIN\FeatureControl\FEATURE_MAXCONNECTIONSPERSERVER" "explorer.exe" "10"
    Set-RegDword "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Internet Explorer\MAIN\FeatureControl\FEATURE_MAXCONNECTIONSPERSERVER" "iexplore.exe" "10"
    Set-RegDword "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\ServiceProvider" "LocalPriority" "4"
    Set-RegDword "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\ServiceProvider" "HostsPriority" "5"
    Set-RegDword "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\ServiceProvider" "DnsPriority" "6"
    Set-RegDword "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\ServiceProvider" "NetbtPriority" "7"
}

function Invoke-ThrottlingTweaks {
    Write-Host "Set QoS, throttling, memory and port values"
    Set-RegDword "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" "NetworkThrottlingIndex" "4294967295"
    Set-RegDword "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" "SystemResponsiveness" "0"
    Set-RegDword "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\Psched" "NonBestEffortLimit" "0"
    Set-RegDword "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\QoS" "Do not use NLA" "1"
    Set-RegDword "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters" "Size" "1"
    Set-RegDword "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" "LargeSystemCache" "0"
    Set-RegDword "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters" "MaxUserPort" "65534"
    Set-RegDword "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters" "TcpTimedWaitDelay" "30"
}

function Invoke-IPReset {
    try {
        & netsh.exe int ip reset | Out-Null
        # Windows 10/11 returns exit code 1 when one protected entry is denied even though the reset succeeds.
        if ($LASTEXITCODE -eq 1) {
            Write-Host "ip reset completed with one protected entry skipped (restart required)."
        } elseif ($LASTEXITCODE -ne 0) {
            Write-Warning "ip reset failed (exit code $LASTEXITCODE)."
        }
    } catch {
        Write-Warning "ip reset failed: $($_.Exception.Message)"
    }
}

function Invoke-ResetTweaks {
    Write-Host "Resetting TCP/IP stack..."
    Invoke-NativeStep "winsock reset" "netsh.exe" @("winsock", "reset")
    Invoke-IPReset
    Invoke-NativeStep "ipconfig release" "ipconfig.exe" @("/release")
    Invoke-NativeStep "ipconfig renew" "ipconfig.exe" @("/renew")
    Invoke-NativeStep "ipconfig flushdns" "ipconfig.exe" @("/flushdns")
    Invoke-NativeStep "ipconfig registerdns" "ipconfig.exe" @("/registerdns")
}

function Invoke-AutoTuneTweaks {
    Write-Host "Set TCP settings"
    Invoke-SafeStep "AutoTuningLevel" { Set-NetTCPSetting -SettingName Internet -AutoTuningLevelLocal Normal -ErrorAction Stop }
    Invoke-SafeStep "ScalingHeuristics" { Set-NetTCPSetting -SettingName Internet -ScalingHeuristics Disabled -ErrorAction Stop }
    Invoke-NativeStep "CongestionProvider CTCP" "netsh.exe" @("int", "tcp", "set", "supplemental", "internet", "congestionprovider=ctcp")
    Invoke-SafeStep "EcnCapability" { Set-NetTCPSetting -SettingName Internet -EcnCapability Disabled -ErrorAction Stop }
    Invoke-SafeStep "Timestamps" { Set-NetTCPSetting -SettingName Internet -Timestamps Disabled -ErrorAction Stop }
    Invoke-SafeStep "MaxSynRetransmissions" { Set-NetTCPSetting -SettingName Internet -MaxSynRetransmissions 2 -ErrorAction Stop }
    Invoke-SafeStep "NonSackRttResiliency" { Set-NetTCPSetting -SettingName Internet -NonSackRttResiliency Disabled -ErrorAction Stop }
    Invoke-SafeStep "InitialRto" { Set-NetTCPSetting -SettingName Internet -InitialRtoMs 2000 -ErrorAction Stop }
    Invoke-SafeStep "MinRto" { Set-NetTCPSetting -SettingName Internet -MinRtoMs 300 -ErrorAction Stop }

    Invoke-SafeStep "ReceiveSideScaling" { Set-NetOffloadGlobalSetting -ReceiveSideScaling Enabled -ErrorAction Stop }
    Invoke-SafeStep "ReceiveSegmentCoalescing" { Set-NetOffloadGlobalSetting -ReceiveSegmentCoalescing Enabled -ErrorAction Stop }
    Invoke-SafeStep "Chimney" { Set-NetOffloadGlobalSetting -Chimney Disabled -ErrorAction Stop }

    Set-RegDword "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters" "DefaultTTL" "64"
    Set-RegDword "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters" "EnableTCPChimney" "0"

    Write-Host "Set adapter optimization and MTU values"
    $adapters = Get-TargetAdapters
    foreach ($adapter in $adapters) {
        $name = [string]$adapter.Name
        # Virtual adapters do not expose these offload settings.
        $chk = $null; try { $chk = Get-NetAdapterChecksumOffload -Name $name -ErrorAction Stop } catch { }
        if ($null -ne $chk) { Invoke-SafeStep "Checksum offload $name" { Disable-NetAdapterChecksumOffload -Name $name -Confirm:$false -ErrorAction Stop } }
        $lso = $null; try { $lso = Get-NetAdapterLso -Name $name -ErrorAction Stop } catch { }
        if ($null -ne $lso) { Invoke-SafeStep "LSO $name" { Disable-NetAdapterLso -Name $name -Confirm:$false -ErrorAction Stop } }
        Set-NagleInterface $adapter
        Set-AdapterMtu $adapter
    }
    Set-RegDword "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\MSMQ\Parameters" "TCPNoDelay" "1"
}

function Invoke-NagleTweaks {
    Write-Host "Disable Nagle algorithm"
    foreach ($adapter in (Get-TargetAdapters)) { Set-NagleInterface $adapter }
    Set-RegDword "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\MSMQ\Parameters" "TCPNoDelay" "1"
}

function Invoke-GamingNetTweaks {
    Write-Host "Disable interrupt moderation on active adapters"
    try {
        $adapters = @(Get-NetAdapter -ErrorAction Stop | Where-Object { $_.Status -eq "Up" })
        foreach ($adapter in $adapters) {
            $name = [string]$adapter.Name
            # Locale-independent keyword; virtual adapters do not expose this property.
            $prop = Get-NetAdapterAdvancedProperty -Name $name -ErrorAction SilentlyContinue | Where-Object { $_.RegistryKeyword -eq '*InterruptModeration' } | Select-Object -First 1
            if ($null -eq $prop) { continue }
            Invoke-SafeStep "Interrupt moderation $name" { Set-NetAdapterAdvancedProperty -Name $name -RegistryKeyword '*InterruptModeration' -RegistryValue 0 -ErrorAction Stop }
        }
    } catch {
        Write-Warning "Get-NetAdapter failed: $($_.Exception.Message)"
    }
}

function Invoke-IPv6Tweaks {
    Write-Host "Disable IPv6 binding"
    Invoke-SafeStep "Disable IPv6" { Get-NetAdapterBinding -ComponentID ms_tcpip6 -ErrorAction Stop | Disable-NetAdapterBinding -PassThru -ErrorAction Stop | Out-Null }
}

function Invoke-DnsClientTweaks {
    Write-Host "Set DNS Client service to manual"
    Set-RegDword "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\Dnscache" "Start" "3"
}

Import-Module NetTCPIP -ErrorAction SilentlyContinue

$validIds = @("AUTOTUNE", "SCALING", "THROTTLING", "NETRESET", "NAGLE", "GAMING_NET", "IPV6", "DNSCLIENT")
$ids = ConvertTo-InternetIdList $ApplyOnly

if (-not $Silent -and $ids.Count -eq 0) {
    $ids = @("AUTOTUNE", "SCALING", "THROTTLING")
}
if ($ids -contains "ALL") {
    $ids = @($ids | Where-Object { $_ -ne "ALL" }) + @("AUTOTUNE", "SCALING", "THROTTLING")
}

foreach ($id in $ids) {
    if ($validIds -notcontains $id) { Write-Warning "Unknown internet tweak ID ignored: $id" }
}

# Reset first so the stack reset cannot undo the tweaks applied after it.
if ($ids -contains "NETRESET")   { Invoke-ResetTweaks }
if ($ids -contains "AUTOTUNE")   { Invoke-AutoTuneTweaks }
if ($ids -contains "SCALING")    { Invoke-ScalingTweaks }
if ($ids -contains "THROTTLING") { Invoke-ThrottlingTweaks }
if ($ids -contains "NAGLE")      { Invoke-NagleTweaks }
if ($ids -contains "GAMING_NET") { Invoke-GamingNetTweaks }
if ($ids -contains "IPV6")       { Invoke-IPv6Tweaks }
if ($ids -contains "DNSCLIENT")  { Invoke-DnsClientTweaks }
