#Requires -Version 5.1
#Requires -RunAsAdministrator

param([Parameter(Mandatory)][guid]$VMId)

$ErrorActionPreference = 'Stop'
$vm = Get-VM -Id $VMId
$root = Join-Path 'C:\ExaBackups' $vm.Id.ToString()
New-Item -ItemType Directory -Path $root -Force | Out-Null
if ((Get-Item -LiteralPath 'C:\ExaBackups').Attributes -band [IO.FileAttributes]::ReparsePoint -or
    (Get-Item -LiteralPath $root).Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw 'The backup directories must not be reparse points.'
}

$lock = [IO.File]::Open((Join-Path $root '.backup.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
try {
    $now = [DateTime]::UtcNow
    $date = $now.ToString('yyMMdd', [cultureinfo]::InvariantCulture)
    $safeName = $vm.Name -replace '[^a-zA-Z0-9._-]', '-'
    $label = "$safeName-$date"
    $version = $label
    $number = 2
    while ((Test-Path -LiteralPath (Join-Path $root $version)) -or
           (Test-Path -LiteralPath (Join-Path $root "$version.partial"))) {
        $version = '{0}-{1:D2}' -f $label, $number
        $number++
    }
    $exportPath = Join-Path $root "$version.partial"
    $completedPath = Join-Path $root $version

    $disks = @(Get-VMHardDiskDrive -VM $vm)
    if ($disks.Count -eq 0 -or @($disks | Where-Object { -not $_.Path }).Count -gt 0) {
        throw 'Backup requires a VM with file-backed virtual disks.'
    }
    $requiredBytes = 1GB + $vm.MemoryAssigned
    foreach ($disk in $disks) {
        $requiredBytes += (Get-Item -LiteralPath $disk.Path).Length
    }
    if ((Get-PSDrive -Name C).Free -lt $requiredBytes) {
        throw 'Insufficient space for a new export. Existing backups were kept.'
    }

    New-Item -ItemType Directory -Path $exportPath | Out-Null
    try {
        Export-VM -VM $vm -Path $exportPath
        $configs = @(Get-ChildItem -LiteralPath $exportPath -Filter "$VMId.vmcx" -File -Recurse |
            Where-Object { $_.Directory.Name -eq 'Virtual Machines' -and $_.Length -gt 0 })
        $exportedDisks = @(Get-ChildItem -LiteralPath $exportPath -File -Recurse |
            Where-Object { $_.Extension -in '.vhd', '.vhdx' -and $_.Length -gt 0 })
        if ($configs.Count -ne 1 -or $exportedDisks.Count -lt $disks.Count) {
            throw 'The export did not contain the expected configuration and disks.'
        }
        Set-Content -LiteralPath (Join-Path $exportPath '.exa-complete') -Value ([DateTimeOffset]::UtcNow.ToString('o', [cultureinfo]::InvariantCulture))
        Rename-Item -LiteralPath $exportPath -NewName $version
    }
    catch {
        if (Test-Path -LiteralPath $exportPath) {
            Remove-Item -LiteralPath $exportPath -Recurse -Force
        }
        throw
    }

    Write-Host "Backup completed: $completedPath"
    $oldBackups = @(Get-ChildItem -LiteralPath $root -Directory |
        Where-Object {
            $_.Name -match '\A[a-zA-Z0-9._-]+-\d{6}(?:-\d{2,})?\z' -and
            -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint)
        } | ForEach-Object {
            $marker = Join-Path $_.FullName '.exa-complete'
            if (Test-Path -LiteralPath $marker -PathType Leaf) {
                $time = [DateTimeOffset]::MinValue
                $content = (Get-Content -LiteralPath $marker -Raw).Trim()
                if ([DateTimeOffset]::TryParseExact($content, 'o', [cultureinfo]::InvariantCulture,
                    [Globalization.DateTimeStyles]::None, [ref]$time)) {
                    [pscustomobject]@{ FullName = $_.FullName; CompletedUtc = $time.UtcDateTime }
                }
            }
        } | Sort-Object CompletedUtc -Descending | Select-Object -Skip 2)
    foreach ($oldBackup in $oldBackups) {
        Remove-Item -LiteralPath $oldBackup.FullName -Recurse -Force
        Write-Host "Removed old backup: $($oldBackup.FullName)"
    }
}
finally {
    $lock.Dispose()
}
