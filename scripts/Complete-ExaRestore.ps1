#Requires -Version 5.1
#Requires -RunAsAdministrator

param([Parameter(Mandatory)][guid]$RestoredId)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'modules/Zabbix.psm1')
Import-Module (Join-Path $PSScriptRoot 'modules/VmStorage.psm1')

function Get-RetirementDisk {
    param($VM, [string]$ExpectedPath)

    $disks = @(Get-VMHardDiskDrive -VM $VM)
    if (@(Get-VMSnapshot -VM $VM).Count -or $disks.Count -ne 1 -or $disks[0].Path -ne $ExpectedPath) {
        throw 'Expected a single managed disk and no checkpoints on the original.'
    }
    $file = Get-Item -LiteralPath $ExpectedPath
    if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        ($file.Directory.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        ($file.Directory.Parent.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        (Get-VHD -Path $ExpectedPath).ParentPath) {
        throw 'The original disk or its directory has an unsupported layout.'
    }
    if (@(Get-VMHardDiskDrive -VM @(Get-VM) | Where-Object {
        $_.Path -eq $ExpectedPath -and $_.VMId -ne $VM.Id
    }).Count) {
        throw 'Another VM uses the original disk.'
    }
    $file.FullName
}

$restored = Get-VM -Id $RestoredId
$restoreName = $restored.Name
if ($restoreName -notmatch '\Aexa-restore-[a-zA-Z0-9-]+\z' -or
    $restored.Notes -notmatch '\AExamenAbrete restore source: ([0-9a-f-]{36})\z') {
    throw 'Select a restore created with the updated Restore menu.'
}
$sourceId = [guid]$Matches[1]
$original = Get-VM -Id $sourceId
$name = $original.Name
if ($name -notmatch '\Aexa-linux-[0-9]{2,}\z' -or $sourceId -eq $RestoredId) {
    throw 'Replacement is available for original Linux lab clones.'
}
$oldName = "$name-old"
if (Get-VM -Name $oldName -ErrorAction SilentlyContinue) {
    throw "The temporary name $oldName is already in use."
}

$originalAdapters = @(Get-VMNetworkAdapter -VM $original)
$restoreAdapters = @(Get-VMNetworkAdapter -VM $restored)
if ($original.State -ne 'Running' -or $restored.State -ne 'Running' -or
    $originalAdapters.Count -ne 1 -or $restoreAdapters.Count -ne 1 -or
    -not $originalAdapters[0].SwitchName -or $restoreAdapters[0].SwitchName) {
    throw 'Start both VMs and verify that only the original adapter is connected.'
}
$switchName = $originalAdapters[0].SwitchName
$mac = $originalAdapters[0].MacAddress
if ($mac -notmatch '\A[0-9A-F]{12}\z' -or $mac -eq '000000000000') {
    throw 'The original adapter has no usable MAC address.'
}
$diskPath = Get-RetirementDisk -VM $original -ExpectedPath (Join-Path "C:\VMS\$name" "$name.vhdx")

$restoredDisks = @(Get-VMHardDiskDrive -VM $restored)
$restoreDirectory = "C:\VMS\$restoreName"
if ($restoredDisks.Count -ne 1 -or
    (Split-Path -Parent $restoredDisks[0].Path) -ne $restoreDirectory -or
    (Get-VHD -Path $restoredDisks[0].Path).ParentPath) {
    throw 'The restored VM must have one independent VHDX in its own directory.'
}

$tokenPath = Join-Path $env:LOCALAPPDATA 'ExamenAbrete-zabbix-token.txt'
$api = @{
    Uri = 'http://127.0.0.1:8080/zabbix/api_jsonrpc.php'
    Token = (Get-Content -LiteralPath $tokenPath -Raw).Trim() | ConvertTo-SecureString
}
$hostQuery = @{
    output = @('host', 'hostid', 'status')
    filter = @{ host = @($name) }
    selectInterfaces = @('interfaceid', 'type', 'main', 'useip', 'ip')
}
$hosts = @(Invoke-ZabbixApi @api -Method 'host.get' -Parameters $hostQuery)
$interfaces = @($hosts.interfaces | Where-Object { $_.type -eq '1' -and $_.main -eq '1' -and $_.useip -eq '1' })
if ($hosts.Count -ne 1 -or $hosts[0].status -ne '0' -or $interfaces.Count -ne 1 -or
    $interfaces[0].ip -notin $originalAdapters[0].IPAddresses) {
    throw 'Expected an enabled Zabbix host with an agent interface matching the original VM IP.'
}
$hostId = $hosts[0].hostid
$interface = $interfaces[0]
$itemQuery = @{
    hostids = @($hostId)
    output = @('lastclock')
    filter = @{ key_ = @('vm.memory.size[available]') }
}
$items = @(Invoke-ZabbixApi @api -Method 'item.get' -Parameters $itemQuery)
if ($items.Count -ne 1 -or [long]$items[0].lastclock -le 0) {
    throw 'Verify that Zabbix has already collected an Available memory sample.'
}

Write-Host "Replace $name ($sourceId) with $restoreName ($RestoredId) on $switchName."
Write-Host "After the restored VM passes monitoring checks, the original VM and $diskPath will be deleted."
if ((Read-Host 'Confirm the restored guest booted in the console and type 0000 to proceed') -cne '0000') {
    Write-Host 'Replacement cancelled.'
    return
}

try {
    Invoke-ZabbixApi @api -Method 'host.update' -Parameters @{ hostid = $hostId; status = 1 } | Out-Null
    $disabled = @(Invoke-ZabbixApi @api -Method 'host.get' -Parameters $hostQuery)
    if ($disabled.Count -ne 1 -or $disabled[0].hostid -ne $hostId -or $disabled[0].status -ne '1') {
        throw 'Could not verify that Zabbix monitoring was paused.'
    }
    Disconnect-VMNetworkAdapter -VMNetworkAdapter (Get-VMNetworkAdapter -VM $original)
    Stop-VM -VM $restored -Confirm:$false
    Get-VMNetworkAdapter -VM $restored | Set-VMNetworkAdapter -StaticMacAddress $mac
    Connect-VMNetworkAdapter -VMNetworkAdapter (Get-VMNetworkAdapter -VM $restored) -SwitchName $switchName
    Start-VM -VM $restored

    $deadline = (Get-Date).AddMinutes(3)
    do {
        $ip = (Get-VMNetworkAdapter -VM $restored).IPAddresses |
            Where-Object { $_ -match '^10\.6\.69\.\d{1,3}$' } | Select-Object -First 1
        if ($ip) { break }
        Start-Sleep -Seconds 3
    } while ((Get-Date) -lt $deadline)
    if (-not $ip) {
        throw 'Hyper-V did not report a lab IPv4 address. Check DHCP, Netplan and KVP in the restored guest.'
    }

    Invoke-ZabbixApi @api -Method 'hostinterface.update' -Parameters @{
        interfaceid = $interface.interfaceid
        ip = $ip
    } | Out-Null
    $cutoverTime = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    Invoke-ZabbixApi @api -Method 'host.update' -Parameters @{ hostid = $hostId; status = 0 } | Out-Null
    $deadline = (Get-Date).AddMinutes(3)
    do {
        $samples = @(Invoke-ZabbixApi @api -Method 'item.get' -Parameters $itemQuery)
        if ($samples.Count -eq 1 -and [long]$samples[0].lastclock -gt $cutoverTime -and
            [long]$samples[0].lastclock -gt [long]$items[0].lastclock) { break }
        Start-Sleep -Seconds 5
    } while ((Get-Date) -lt $deadline)
    if ($samples.Count -ne 1 -or [long]$samples[0].lastclock -le $cutoverTime -or
        [long]$samples[0].lastclock -le [long]$items[0].lastclock) {
        throw 'Zabbix did not receive a new Available memory sample after cutover.'
    }
    Write-Host "Zabbix received fresh data from $ip."

    Stop-VM -VM $original -Confirm:$false
    $original = Get-VM -Id $sourceId
    if ($original.State -ne 'Off') { throw 'The original VM is still running.' }
    $diskPath = Get-RetirementDisk -VM $original -ExpectedPath $diskPath
    Rename-VM -VM $original -NewName $oldName
    Rename-VM -VM $restored -NewName $name
}
catch {
    $failure = $_
    try {
        $restored = Get-VM -Id $RestoredId
        $original = Get-VM -Id $sourceId
        Disconnect-VMNetworkAdapter -VMNetworkAdapter (Get-VMNetworkAdapter -VM $restored)
        if ($restored.Name -ne $restoreName) { Rename-VM -VM $restored -NewName $restoreName }
        if ($original.Name -ne $name) { Rename-VM -VM $original -NewName $name }
        Connect-VMNetworkAdapter -VMNetworkAdapter (Get-VMNetworkAdapter -VM $original) -SwitchName $switchName
        if ($original.State -eq 'Off') { Start-VM -VM $original }
        Invoke-ZabbixApi @api -Method 'hostinterface.update' -Parameters @{
            interfaceid = $interface.interfaceid
            ip = $interface.ip
        } | Out-Null
        Invoke-ZabbixApi @api -Method 'host.update' -Parameters @{ hostid = $hostId; status = 0 } | Out-Null
    }
    catch {
        throw "Replacement failed: $failure. Rollback needs manual attention: $_. Original VM ID: $sourceId."
    }
    throw "Replacement rolled back. Original VM and disk kept. $failure"
}

$original = Get-VM -Id $sourceId
$replacement = Get-VM -Id $RestoredId
if ($original.Name -ne $oldName -or $original.State -ne 'Off' -or
    $replacement.Name -ne $name -or $replacement.State -ne 'Running') {
    throw 'VM names or power states changed before retirement. Inspect both VM IDs.'
}
$diskPath = Get-RetirementDisk -VM $original -ExpectedPath $diskPath
Remove-VM -VM $original -Confirm:$false
try {
    Remove-Item -LiteralPath $diskPath -Confirm:$false
}
catch {
    throw "Replacement is running. The old VM was removed, but disk cleanup failed at ${diskPath}: $_"
}
try {
    Remove-ExaRetiredCloneFolder -DiskPath $diskPath
}
catch {
    Write-Warning "VM and disk removed. Folder cleanup skipped or incomplete: $($_.Exception.Message)"
}
Write-Host "Replacement complete: $name ($RestoredId), IP $ip. Old VM and VHDX removed."
