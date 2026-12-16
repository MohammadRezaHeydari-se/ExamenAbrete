#Requires -Version 5.1
#Requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'
foreach ($module in 'HyperVClone', 'CloudInit', 'Zabbix') {
    Import-Module (Join-Path $PSScriptRoot "modules/$module.psm1")
}

$baseName = 'exa-ubuntu-base'
$vmRoot = 'C:\VMS'
$switchName = 'Intel(R) Ethernet Connection (2) I219-LM - Virtual Switch'
$zabbixServer = '10.6.69.230'
$tokenFile = Join-Path $env:LOCALAPPDATA 'ExamenAbrete-zabbix-token.txt'
$oscdimgPath = Join-Path ${env:ProgramFiles(x86)} `
    'Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe'

foreach ($path in $tokenFile, $oscdimgPath) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Required file not found: $path"
    }
}

$baseDisk = Get-ExaBaseDisk -Name $baseName -SwitchName $switchName
$baseFirmware = Get-VMFirmware -VMName $baseName
$api = @{
    Uri = 'http://127.0.0.1:8080/zabbix/api_jsonrpc.php'
    Token = (Get-Content -LiteralPath $tokenFile -Raw).Trim() | ConvertTo-SecureString
}

$groups = @(Invoke-ZabbixApi @api -Method 'hostgroup.get' -Parameters @{
    output = @('groupid')
    filter = @{ name = @('Linux servers') }
})
$templates = @(Invoke-ZabbixApi @api -Method 'template.get' -Parameters @{
    output = @('templateid')
    filter = @{ host = @('Linux by Zabbix agent') }
})
if ($groups.Count -ne 1 -or $templates.Count -ne 1) {
    throw 'Expected one Linux host group and one matching Zabbix template.'
}

$existingNames = @(Get-VM | Select-Object -ExpandProperty Name)
$number = 1
do {
    $cloneName = 'exa-linux-{0:D2}' -f $number
    $cloneDir = Join-Path $vmRoot $cloneName
    $number++
    $nameInUse = ($existingNames -contains $cloneName) -or (Test-Path -LiteralPath $cloneDir)
    if (-not $nameInUse) {
        $hostsWithName = @(Invoke-ZabbixApi @api -Method 'host.get' -Parameters @{
            output = @('hostid')
            filter = @{ host = @($cloneName) }
        })
        $nameInUse = $hostsWithName.Count -gt 0
    }
} while ($nameInUse)

Write-Host "Creating $cloneName in $cloneDir"
New-Item -ItemType Directory -Path $cloneDir | Out-Null
try {
    $cloneDisk = Join-Path $cloneDir "$cloneName.vhdx"
    Copy-Item -LiteralPath $baseDisk -Destination $cloneDisk
    $seedIso = New-ExaSeedIso -Name $cloneName -Directory $cloneDir `
        -Server $zabbixServer -OscdimgPath $oscdimgPath
    Start-ExaClone -Name $cloneName -Directory $cloneDir -Disk $cloneDisk `
        -SwitchName $switchName -SeedIso $seedIso -BaseFirmware $baseFirmware

    Write-Host "Waiting for a DHCP address for $cloneName"
    $cloneIP = Wait-ExaCloneAddress -Name $cloneName

    Write-Host "Registering $cloneName ($cloneIP) in Zabbix"
    $registered = Invoke-ZabbixApi @api -Method 'host.create' -Parameters @{
        host = $cloneName
        interfaces = @(@{ type = 1; main = 1; useip = 1; ip = $cloneIP; dns = ''; port = '10050' })
        groups = @(@{ groupid = $groups[0].groupid })
        templates = @(@{ templateid = $templates[0].templateid })
    }

    Write-Host "Waiting for an Available memory sample from $cloneName"
    $deadline = (Get-Date).AddMinutes(10)
    do {
        $items = @(Invoke-ZabbixApi @api -Method 'item.get' -Parameters @{
            output = @('lastclock', 'lastvalue')
            hostids = @($registered.hostids[0])
            filter = @{ key_ = @('vm.memory.size[available]') }
        })
        if ($items.Count -eq 1 -and [long]$items[0].lastclock -gt 0) {
            Write-Host "SUCCESS: $cloneName ($cloneIP) is monitored. Available memory: $($items[0].lastvalue) bytes."
            return
        }
        Start-Sleep -Seconds 10
    } while ((Get-Date) -lt $deadline)

    throw 'The host was registered, but no memory sample arrived before the timeout.'
}
catch {
    Write-Warning "Inspect $cloneName and $cloneDir before retrying. Created resources are kept for diagnosis."
    throw
}
