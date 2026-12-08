#Requires -Version 5.1
#Requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'modules/VmDetails.psm1')

function Select-ExaVM {
    param([switch]$ForRemoval)

    $machines = @(Get-VM | Sort-Object Name)
    if ($ForRemoval) {
        $machines = @($machines | Where-Object { $_.Name -match '\Aexa-(linux|windows)-[0-9]{2,}\z' })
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

do {
    Write-Host ''
    Write-Host '1. Create a VM'
    Write-Host '2. List VMs and show details'
    Write-Host '3. Remove a lab VM'
    Write-Host '4. Resume Zabbix monitoring'
    Write-Host '5. Back up a VM'
    Write-Host '6. Restore a VM for offline testing'
    Write-Host '0. Exit'
    $option = Read-Host 'Choose an option'
    try {
        switch ($option) {
            '1' {
                Write-Host '1. Ubuntu Server 24.04'
                if ((Read-Host 'Choose a template (0 to go back)') -eq '1') {
                    & (Join-Path $PSScriptRoot 'New-ExaLinuxClone.ps1')
                }
            }
            '2' {
                $vm = Select-ExaVM
                if ($vm) {
                    Show-ExaVmDetails -VMId $vm.Id
                }
            }
            '3' {
                $vm = Select-ExaVM -ForRemoval
                if ($vm) {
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
            '4' { & (Join-Path $PSScriptRoot 'Resume-ExaMonitoring.ps1') }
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
            '0' { }
            default { Write-Host 'Invalid option.' }
        }
    }
    catch {
        Write-Warning $_.Exception.Message
    }
} while ($option -ne '0')
