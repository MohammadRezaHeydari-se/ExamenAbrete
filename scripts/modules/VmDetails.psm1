$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Zabbix.psm1')

function Show-ExaVmDetails {
    param([guid]$VMId)

    $vm = Get-VM -Id $VMId
    Write-Host "VM: $($vm.Name) | $($vm.State) | $($vm.ProcessorCount) vCPU | $([math]::Round($vm.MemoryAssigned / 1GB, 2)) GiB RAM assigned"
    Get-VMNetworkAdapter -VM $vm |
        Select-Object Name, SwitchName, MacAddress, @{Name='IP';Expression={ $_.IPAddresses -join ', ' }} |
        Format-Table -AutoSize | Out-Host

    foreach ($drive in (Get-VMHardDiskDrive -VM $vm)) {
        if ($drive.Path) {
            $disk = Get-VHD -Path $drive.Path
            Write-Host ('{0}: {1:N2} GiB on host / {2:N2} GiB virtual capacity' -f
                $disk.Path, ($disk.FileSize / 1GB), ($disk.Size / 1GB))
        }
    }

    try {
        $tokenFile = Join-Path $env:LOCALAPPDATA 'ExamenAbrete-zabbix-token.txt'
        $api = @{
            Uri = 'http://127.0.0.1:8080/zabbix/api_jsonrpc.php'
            Token = (Get-Content -LiteralPath $tokenFile -Raw).Trim() | ConvertTo-SecureString
        }
        $records = @(Invoke-ZabbixApi @api -Method 'host.get' -Parameters @{
            output = @('hostid', 'status')
            filter = @{ host = @($vm.Name) }
        })
        if ($records.Count -ne 1) {
            Write-Host 'Zabbix: no matching host visible. Guest OS and volume usage unknown.'
            return
        }

        $monitoring = if ($records[0].status -eq '0') { 'Enabled' } else { 'Disabled' }
        Write-Host "Zabbix monitoring: $monitoring"
        $items = @(Invoke-ZabbixApi @api -Method 'item.get' -Parameters @{
            output = @('key_', 'lastvalue', 'lastclock')
            hostids = @($records[0].hostid)
            search = @{ key_ = @('system.sw.os', 'system.uname', 'vfs.fs.') }
            searchByAny = $true
        } | Where-Object { [long]$_.lastclock -gt 0 })

        $os = $items | Where-Object { $_.key_ -in 'system.sw.os', 'system.sw.os[full]', 'system.uname' } |
            Sort-Object @{Expression={ $_.key_ -eq 'system.uname' }} | Select-Object -First 1
        if ($os) {
            Write-Host "Guest OS (last Zabbix sample): $($os.lastvalue)"
        }
        else {
            Write-Host 'Guest OS: unknown'
        }

        $volumes = @($items | ForEach-Object {
            if ($_.key_ -match '^vfs\.fs\.(?:dependent\.)?size\[(.+),(total|used|free|pfree|pused)\]$') {
                $value = if ($Matches[2] -in 'pfree', 'pused') {
                    "$($_.lastvalue)%"
                }
                else {
                    '{0:N2} GiB' -f ([double]$_.lastvalue / 1GB)
                }
                [pscustomobject]@{
                    Volume = $Matches[1].Trim('"')
                    Metric = $Matches[2]
                    Value = $value
                    SampleUTC = [DateTimeOffset]::FromUnixTimeSeconds([long]$_.lastclock).UtcDateTime.ToString('u')
                }
            }
        })
        if ($volumes.Count -gt 0) {
            $volumes | Sort-Object Volume, Metric | Format-Table -AutoSize | Out-Host
        }
        else {
            Write-Host 'Guest volume usage: no samples in Zabbix.'
        }
    }
    catch {
        Write-Warning "Zabbix details unavailable. $($_.Exception.Message)"
    }
}

Export-ModuleMember -Function Show-ExaVmDetails
