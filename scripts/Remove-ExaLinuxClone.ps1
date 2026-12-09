#Requires -Version 5.1
#Requires -RunAsAdministrator

[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('\Aexa-(?:linux|windows)-[0-9]{2,}\z')]
    [string]$Name,
    [guid]$VMId = [guid]::Empty
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'modules/Zabbix.psm1')
Import-Module (Join-Path $PSScriptRoot 'modules/VmStorage.psm1')

$expectedDisk = Join-Path (Join-Path 'C:\VMS' $Name) "$Name.vhdx"
$allVms = @(Get-VM)
$targets = @($allVms | Where-Object { $_.Name -eq $Name })
if ($targets.Count -ne 1) {
    throw "Expected one Hyper-V VM named $Name. Inspect any remaining disk manually: $expectedDisk"
}
$vm = $targets[0]
if ($VMId -ne [guid]::Empty -and $vm.Id -ne $VMId) {
    throw "The selected VM identity has changed. Refresh the list."
}

if (@(Get-VMSnapshot -VM $vm).Count -ne 0) {
    throw "The VM has checkpoints. Review them before retiring $Name."
}
$disks = @(Get-VMHardDiskDrive -VM $vm)
if ($disks.Count -ne 1 -or $disks[0].Path -ne $expectedDisk) {
    throw "Expected exactly one attached disk at $expectedDisk."
}
$disk = Get-Item -LiteralPath $expectedDisk
if ($disk.PSIsContainer -or
    ($disk.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
    ($disk.Directory.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
    ($disk.Directory.Parent.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw "Unexpected file or directory type at $expectedDisk."
}
if ((Get-VHD -Path $expectedDisk).ParentPath) {
    throw "The disk depends on a parent VHD."
}
$otherDisks = @(Get-VMHardDiskDrive -VM $allVms |
    Where-Object { $_.VMId -ne $vm.Id -and $_.Path -eq $expectedDisk })
if ($otherDisks.Count -ne 0) {
    throw "Another VM references $expectedDisk."
}

$tokenFile = Join-Path $env:LOCALAPPDATA 'ExamenAbrete-zabbix-token.txt'
$api = @{
    Uri = 'http://127.0.0.1:8080/zabbix/api_jsonrpc.php'
    Token = (Get-Content -LiteralPath $tokenFile -Raw).Trim() | ConvertTo-SecureString
}
$lookup = @{
    output = @('hostid', 'host', 'status')
    filter = @{ host = @($Name) }
}
$matchesByName = @(Invoke-ZabbixApi @api -Method 'host.get' -Parameters $lookup)
if ($matchesByName.Count -ne 1 -or $matchesByName[0].host -ne $Name) {
    throw "Expected one accessible Zabbix host named $Name."
}
$hostId = $matchesByName[0].hostid
$target = "$Name (Hyper-V ID $($vm.Id), Zabbix ID $hostId, disk $expectedDisk)"
if (-not $PSCmdlet.ShouldProcess($target, 'Disable monitoring, remove VM and delete VHDX')) {
    return
}

if ([string]$matchesByName[0].status -ne '1') {
    Invoke-ZabbixApi @api -Method 'host.update' -Parameters @{
        hostid = $hostId
        status = 1
    } | Out-Null
}
$verified = @(Invoke-ZabbixApi @api -Method 'host.get' -Parameters $lookup)
if ($verified.Count -ne 1 -or $verified[0].hostid -ne $hostId -or
    [string]$verified[0].status -ne '1') {
    throw "Could not verify that monitoring is disabled for $Name."
}

Write-Host "Zabbix: monitoring disabled for $Name."

if ($vm.State -ne 'Off') {
    Stop-VM -VM $vm -Confirm:$false
}
$vm = Get-VM -Id $vm.Id
if ($vm.State -ne 'Off') {
    throw "The VM is not off. Monitoring is disabled. Check VM state before retrying."
}
Remove-VM -VM $vm -Confirm:$false
Write-Host "Hyper-V: removed $Name."
try {
    Remove-Item -LiteralPath $expectedDisk -Confirm:$false
}
catch {
    throw "VM removed and monitoring disabled. Disk cleanup failed at $expectedDisk. $($_.Exception.Message)"
}
Write-Host "Disk: deleted $expectedDisk."
try {
    Remove-ExaRetiredCloneFolder -DiskPath $expectedDisk
}
catch {
    Write-Warning "VM and disk removed. Folder cleanup skipped or incomplete: $($_.Exception.Message)"
}
