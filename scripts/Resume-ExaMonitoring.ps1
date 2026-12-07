#Requires -Version 5.1
#Requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'modules/Zabbix.psm1')

$tokenFile = Join-Path $env:LOCALAPPDATA 'ExamenAbrete-zabbix-token.txt'
$api = @{
    Uri = 'http://127.0.0.1:8080/zabbix/api_jsonrpc.php'
    Token = (Get-Content -LiteralPath $tokenFile -Raw).Trim() | ConvertTo-SecureString
}
$machines = @(Get-VM | Where-Object {
    $_.State -eq 'Running' -and $_.Name -match '\Aexa-(linux|windows)-[0-9]{2,}\z'
} | Sort-Object Name)
if ($machines.Count -eq 0) {
    Write-Host 'No running lab VMs found.'
    return
}

$disabledHosts = @(Invoke-ZabbixApi @api -Method 'host.get' -Parameters @{
    output = @('host', 'hostid')
    filter = @{ host = @($machines.Name); status = 1 }
})
$choices = @($machines | Where-Object { $_.Name -in $disabledHosts.host })
if ($choices.Count -eq 0) {
    Write-Host 'No running lab VMs with disabled Zabbix monitoring found.'
    return
}

for ($i = 0; $i -lt $choices.Count; $i++) {
    Write-Host ('{0}. {1}' -f ($i + 1), $choices[$i].Name)
}
$number = 0
$inputNumber = Read-Host 'Select a VM number (0 to go back)'
if (-not [int]::TryParse($inputNumber, [ref]$number) -or $number -lt 0 -or $number -gt $choices.Count) {
    throw 'Invalid selection.'
}
if ($number -eq 0) {
    return
}

$selected = $choices[$number - 1]
$selectedHost = @($disabledHosts | Where-Object { $_.host -eq $selected.Name })
if ($selectedHost.Count -ne 1) {
    throw 'Expected one matching Zabbix host.'
}

$lookup = @{
    hostids = @($selectedHost[0].hostid)
    output = @('host', 'status')
    selectInterfaces = @('type', 'main', 'useip', 'ip')
}
if ((Read-Host "Enable Zabbix monitoring for $($selected.Name)? Type YES") -cne 'YES') {
    Write-Host 'Cancelled.'
    return
}

$vm = Get-VM -Id $selected.Id
$records = @(Invoke-ZabbixApi @api -Method 'host.get' -Parameters $lookup)
if ($vm.State -ne 'Running' -or $vm.Name -ne $selected.Name -or
    $records.Count -ne 1 -or $records[0].host -ne $vm.Name -or $records[0].status -ne '1') {
    throw 'The VM or Zabbix host changed. Refresh the list and try again.'
}
$interfaces = @($records[0].interfaces | Where-Object {
    $_.type -eq '1' -and $_.main -eq '1' -and $_.useip -eq '1'
})
$addresses = @((Get-VMNetworkAdapter -VM $vm).IPAddresses)
if ($interfaces.Count -ne 1 -or -not $interfaces[0].ip -or $interfaces[0].ip -notin $addresses) {
    throw 'The Zabbix agent IP does not match an address reported by Hyper-V. Verify the VM IP and Zabbix interface before retrying.'
}

Invoke-ZabbixApi @api -Method 'host.update' -Parameters @{
    hostid = $selectedHost[0].hostid
    status = 0
} | Out-Null
$verified = @(Invoke-ZabbixApi @api -Method 'host.get' -Parameters $lookup)
if ($verified.Count -ne 1 -or $verified[0].status -ne '0') {
    throw 'Could not verify the new Zabbix status. Check it before retrying.'
}
Write-Host "Zabbix monitoring enabled for $($vm.Name). Check Latest data for fresh metrics."
