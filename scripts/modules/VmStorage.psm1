function Remove-ExaRetiredCloneFolder {
    param([Parameter(Mandatory)][string]$DiskPath)

    $directory = Split-Path -Parent $DiskPath
    $name = Split-Path -Leaf $directory
    if ((Split-Path -Parent $directory) -ne 'C:\VMS' -or
        $name -notmatch '\Aexa-(linux|windows)-[0-9]{2,}\z' -or
        (Test-Path -LiteralPath $DiskPath)) {
        throw 'Expected a retired clone directory with its disk already removed.'
    }

    $folder = Get-Item -LiteralPath $directory -Force -ErrorAction Stop
    if (($folder.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        ($folder.Parent.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'The retired clone directory is a reparse point.'
    }

    $machines = @(Get-VM -ErrorAction Stop)
    $checkpoints = @($machines | Get-VMSnapshot -ErrorAction Stop)
    $paths = @($machines.Path) + @($machines.ConfigurationLocation) +
        @($machines.SnapshotFileLocation) + @($machines.SmartPagingFilePath)
    foreach ($vm in $machines) {
        $paths += @((Get-VMHardDiskDrive -VM $vm -ErrorAction Stop).Path)
        $paths += @((Get-VMDvdDrive -VM $vm -ErrorAction Stop).Path)
    }
    foreach ($checkpoint in $checkpoints) {
        $paths += @((Get-VMHardDiskDrive -VMSnapshot $checkpoint -ErrorAction Stop).Path)
        $paths += @((Get-VMDvdDrive -VMSnapshot $checkpoint -ErrorAction Stop).Path)
    }
    if ($paths | Where-Object { $_ -eq $directory -or $_ -like "$directory\*" }) {
        throw 'A registered VM or checkpoint still references the retired clone directory.'
    }

    $entries = @(Get-ChildItem -LiteralPath $directory -Force -Recurse -ErrorAction Stop)
    $unexpected = @($entries | Where-Object {
        ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        (-not $_.PSIsContainer -and $_.FullName -notin @(
            "$directory\seed.iso", "$directory\seed\meta-data", "$directory\seed\user-data"
        ))
    })
    if ($unexpected.Count) {
        throw "Folder kept because it contains unexpected content: $($unexpected[0].FullName)"
    }

    foreach ($file in $entries | Where-Object { -not $_.PSIsContainer }) {
        Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
    }
    foreach ($entry in $entries | Where-Object PSIsContainer | Sort-Object { $_.FullName.Length } -Descending) {
        [IO.Directory]::Delete($entry.FullName)
    }
    [IO.Directory]::Delete($directory)
    Write-Host "Disk: removed retired clone folder $directory."
}

Export-ModuleMember -Function Remove-ExaRetiredCloneFolder
