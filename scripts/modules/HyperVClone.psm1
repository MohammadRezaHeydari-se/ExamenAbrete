$ErrorActionPreference = 'Stop'

function Get-ExaBaseDisk {
    param([string]$Name, [string]$SwitchName)

    $vm = Get-VM -Name $Name
    if ($vm.State -ne 'Off' -or $vm.Generation -ne 2) {
        throw 'The base VM must be a powered-off Generation 2 VM.'
    }

    Get-VMSwitch -Name $SwitchName | Out-Null
    $disks = @(Get-VMHardDiskDrive -VMName $Name)
    if ($disks.Count -ne 1 -or -not $disks[0].Path) {
        throw 'The base VM must have one virtual hard disk.'
    }
    if ((Get-VHD -Path $disks[0].Path).ParentPath) {
        throw 'The base VHD depends on a parent disk.'
    }

    $disks[0].Path
}

function Start-ExaClone {
    param([string]$Name, [string]$Directory, [string]$Disk, [string]$SwitchName, [string]$SeedIso,
        [Parameter(Mandatory)]$BaseFirmware)

    $vm = New-VM -Name $Name -Generation 2 -MemoryStartupBytes 2GB `
        -VHDPath $Disk -Path $Directory -SwitchName $SwitchName
    Set-VMProcessor -VM $vm -Count 2
    $secureBoot = @{ EnableSecureBoot = $BaseFirmware.SecureBoot }
    if ($BaseFirmware.SecureBoot -eq 'On') {
        $secureBoot.SecureBootTemplateId = $BaseFirmware.SecureBootTemplateId
    }
    Set-VMFirmware -VM $vm @secureBoot
    Add-VMDvdDrive -VM $vm -Path $SeedIso | Out-Null
    Start-VM -VM $vm | Out-Null
}

function Wait-ExaCloneAddress {
    param([string]$Name)

    $deadline = (Get-Date).AddMinutes(5)
    do {
        $address = (Get-VMNetworkAdapter -VMName $Name).IPAddresses |
            Where-Object { $_ -match '^10\.6\.69\.\d{1,3}$' } |
            Select-Object -First 1
        if ($address) {
            return $address
        }
        Start-Sleep -Seconds 5
    } while ((Get-Date) -lt $deadline)

    throw "Timed out waiting for an IPv4 address from Hyper-V KVP for $Name."
}

Export-ModuleMember -Function Get-ExaBaseDisk, Start-ExaClone, Wait-ExaCloneAddress
