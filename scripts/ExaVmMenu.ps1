#Requires -Version 5.1
#Requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'modules/VmDetails.psm1')

function Select-ExaVM {
    param([switch]$ForRemoval, [switch]$ForReplacement)

    $machines = @(Get-VM | Sort-Object Name)
    if ($ForRemoval) {
        $machines = @($machines | Where-Object { $_.Name -match '\Aexa-(linux|windows)-[0-9]{2,}\z' })
    }
    if ($ForReplacement) {
        $machines = @($machines | Where-Object {
            $_.Name -match '\Aexa-restore-' -and $_.State -eq 'Running' -and
            $_.Notes -like 'ExamenAbrete restore source: *'
        })
    }
    if ($machines.Count -eq 0) {
        Write-Host 'No matching virtual machines.'
        return
    }

    for ($index = 0; $index -lt $machines.Count; $index++) {
        $vm = $machines[$index]
        Write-Host ('{0}. {1} ({2})' -f ($index + 1), $vm.Name, $vm.State)
    }
    $number = 0
    $selection = Read-Host 'Select a VM number (0 to go back)'
    if (-not [int]::TryParse($selection, [ref]$number) -or
        $number -lt 0 -or $number -gt $machines.Count) {
        Write-Host 'Invalid selection.'
        return
    }
    if ($number -gt 0) {
        $machines[$number - 1]
    }
}

function Select-ExaBackup {
    $backupRoot = 'C:\ExaBackups'
    if (-not (Test-Path -LiteralPath $backupRoot -PathType Container)) {
        Write-Host "No backup directory found at $backupRoot."
        return
    }

    $backups = @(Get-ChildItem -LiteralPath $backupRoot -Filter '*.vmcx' -File -Recurse |
        ForEach-Object {
            $config = $_
            if ($config.Length -gt 0 -and $config.Directory.Name -eq 'Virtual Machines') {
                $export = $config.Directory.Parent
                $version = $export.Parent
                $group = $version.Parent
                $isManual = $group.FullName -eq $backupRoot -and
                    $version.Name -match '\A\d{8}-\d{6}\z'
                $isManaged = $group.Parent -and $group.Parent.FullName -eq $backupRoot -and
                    $group.Name -eq $config.BaseName -and $version.Name -notlike '*.partial' -and
                    (Test-Path -LiteralPath (Join-Path $version.FullName '.exa-complete') -PathType Leaf)
                if ($isManual -or $isManaged) {
                    [pscustomobject]@{
                        ConfigPath = $config.FullName
                        VMName = $export.Name
                        Version = $version.Name
                        BackupTime = $version.LastWriteTimeUtc
                    }
                }
            }
        } | Sort-Object BackupTime -Descending)

    if ($backups.Count -eq 0) {
        Write-Host "No completed VM backups found under $backupRoot."
        return
    }
    for ($index = 0; $index -lt $backups.Count; $index++) {
        $backup = $backups[$index]
        Write-Host ('{0}. {1} | {2}' -f ($index + 1), $backup.VMName, $backup.Version)
    }
    $number = 0
    $selection = Read-Host 'Select a backup number (0 to go back)'
    if (-not [int]::TryParse($selection, [ref]$number) -or
        $number -lt 0 -or $number -gt $backups.Count) {
        Write-Host 'Invalid selection.'
        return
    }
    if ($number -gt 0) {
        $backups[$number - 1]
    }
}


function Test-ExaZabbixApi {
    try {
        $response = Invoke-RestMethod -Uri 'http://127.0.0.1:8080/zabbix/api_jsonrpc.php' `
            -Method Post -ContentType 'application/json-rpc' -UseBasicParsing `
            -TimeoutSec 2 -MaximumRedirection 0 `
            -Body '{"jsonrpc":"2.0","method":"apiinfo.version","params":{},"id":1}'
        return ($response.jsonrpc -eq '2.0' -and $response.id -eq 1 -and
            $response.result -match '^\d+\.\d+\.\d+')
    }
    catch {
        return $false
    }
}

function Initialize-ExaZabbixTunnel {
    if (Test-ExaZabbixApi) {
        return
    }

    if ($script:exaTunnel -and -not $script:exaTunnel.HasExited) {
        throw 'The SSH tunnel is running but the Zabbix API did not respond.'
    }

    $ssh = Get-Command ssh.exe -CommandType Application
    $arguments = @(
        '-N'
        '-o', 'BatchMode=no'
        '-o', 'StrictHostKeyChecking=yes'
        '-o', 'ExitOnForwardFailure=yes'
        '-L', '127.0.0.1:8080:127.0.0.1:80'
        'db@10.6.69.230'
    )
    Write-Host 'Enter the Zabbix server SSH password in the separate SSH window.'
    $script:exaTunnel = Start-Process -FilePath $ssh.Source -ArgumentList $arguments -PassThru
    $deadline = (Get-Date).AddMinutes(2)
    do {
        if ($script:exaTunnel.HasExited) {
            throw 'SSH stopped before the Zabbix API became available. Check the password, host key and port 8080.'
        }
        if (Test-ExaZabbixApi) {
            Write-Host 'Zabbix tunnel is ready.'
            return
        }
        Start-Sleep -Seconds 1
    } while ((Get-Date) -lt $deadline)

    Stop-Process -InputObject $script:exaTunnel -ErrorAction SilentlyContinue
    throw 'Timed out waiting for the Zabbix SSH tunnel.'
}

$script:exaTunnel = $null
try {
    do {
        Write-Host ''
        Write-Host '1. Create a VM'
        Write-Host '2. List VMs and show details'
        Write-Host '3. Remove a lab VM'
        Write-Host '4. Resume Zabbix monitoring'
        Write-Host '5. Back up a VM'
        Write-Host '6. Restore a VM for offline testing'
        Write-Host '7. Replace a lab VM with a tested restore'
        Write-Host '0. Exit'
        $option = Read-Host 'Choose an option'
        try {
            switch ($option) {
                '1' {
                    Write-Host '1. Ubuntu Server 24.04'
                    if ((Read-Host 'Choose a template (0 to go back)') -eq '1') {
                        Initialize-ExaZabbixTunnel
                        & (Join-Path $PSScriptRoot 'New-ExaLinuxClone.ps1')
                    }
                }
                '2' {
                    $vm = Select-ExaVM
                    if ($vm) {
                        try {
                            Initialize-ExaZabbixTunnel
                        }
                        catch {
                            Write-Warning $_.Exception.Message
                        }
                        Show-ExaVmDetails -VMId $vm.Id
                    }
                }
                '3' {
                    $vm = Select-ExaVM -ForRemoval
                    if ($vm) {
                        Initialize-ExaZabbixTunnel
                        $removeScript = Join-Path $PSScriptRoot 'Remove-ExaLinuxClone.ps1'
                        & $removeScript -Name $vm.Name -VMId $vm.Id -WhatIf
                        if ((Read-Host "Type 0000 to permanently remove $($vm.Name) and its disk") -ceq '0000') {
                            & $removeScript -Name $vm.Name -VMId $vm.Id -Confirm:$false
                        }
                        else {
                            Write-Host 'Removal cancelled.'
                        }
                    }
                }
                '4' {
                    Initialize-ExaZabbixTunnel
                    & (Join-Path $PSScriptRoot 'Resume-ExaMonitoring.ps1')
                }
                '5' {
                    $vm = Select-ExaVM
                    if ($vm) {
                        & (Join-Path $PSScriptRoot 'Backup-ExaVM.ps1') -VMId $vm.Id
                    }
                }
                '6' {
                    $backup = Select-ExaBackup
                    if ($backup) {
                        $name = Read-Host 'Base name for the test VM (example exa-restore-10, without a date)'
                        if ($name) {
                            & (Join-Path $PSScriptRoot 'Restore-ExaVM.ps1') -ConfigPath $backup.ConfigPath -Name $name
                        }
                    }
                }
                '7' {
                    $vm = Select-ExaVM -ForReplacement
                    if ($vm) {
                        Initialize-ExaZabbixTunnel
                        & (Join-Path $PSScriptRoot 'Complete-ExaRestore.ps1') -RestoredId $vm.Id
                    }
                }
                '0' { }
                default { Write-Host 'Invalid option.' }
            }
        }
        catch {
            Write-Warning $_.Exception.Message
        }
    } while ($option -ne '0')
}
finally {
    if ($script:exaTunnel) {
        if (-not $script:exaTunnel.HasExited) {
            Stop-Process -InputObject $script:exaTunnel -ErrorAction SilentlyContinue
        }
        $script:exaTunnel.Dispose()
    }
}
