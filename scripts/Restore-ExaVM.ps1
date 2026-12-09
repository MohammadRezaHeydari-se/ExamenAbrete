#Requires -Version 5.1
#Requires -RunAsAdministrator

param(
    [Parameter(Mandatory)][string]$ConfigPath,
    [Parameter(Mandatory)][ValidatePattern('\Aexa-restore-[a-zA-Z0-9-]+\z')][string]$Name
)

$ErrorActionPreference = 'Stop'
$config = Get-Item -LiteralPath $ConfigPath
if ($config.PSIsContainer -or $config.Extension -ne '.vmcx' -or
    $config.Directory.Name -ne 'Virtual Machines' -or $config.Length -eq 0) {
    throw 'Select the original VM configuration file in the export Virtual Machines directory.'
}
$date = [DateTime]::UtcNow.ToString('yyMMdd', [cultureinfo]::InvariantCulture)
$label = "$Name-$date"
$Name = $label
$number = 2
$existingNames = @(Get-VM | Select-Object -ExpandProperty Name)
while ($Name -in $existingNames -or (Test-Path -LiteralPath (Join-Path 'C:\VMS' $Name))) {
    $Name = '{0}-{1:D2}' -f $label, $number
    $number++
}
$destination = Join-Path 'C:\VMS' $Name
New-Item -ItemType Directory -Path $destination | Out-Null
$vm = Import-VM -Path $config.FullName -Copy -GenerateNewId `
    -VirtualMachinePath $destination -VhdDestinationPath $destination -SnapshotFilePath $destination

$sourceId = [guid]::Empty
$notes = ''
if ([guid]::TryParse($config.BaseName, [ref]$sourceId)) {
    $notes = "ExamenAbrete restore source: $sourceId"
}
Set-VM -VM $vm -AutomaticStartAction Nothing -Notes $notes
Get-VMNetworkAdapter -VM $vm | Where-Object SwitchName | Disconnect-VMNetworkAdapter
Rename-VM -VM $vm -NewName $Name

if (@(Get-VMNetworkAdapter -VM $vm | Where-Object SwitchName).Count -gt 0) {
    throw 'A restored adapter is still connected. Inspect the VM before booting.'
}
Write-Host "Restored $Name ($($vm.Id)) with no network switch."
Write-Host 'Start it from Hyper-V Manager and verify the guest in the console.'
