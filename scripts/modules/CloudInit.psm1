$ErrorActionPreference = 'Stop'

function New-ExaSeedIso {
    param(
        [string]$Name, [string]$Directory, [string]$Server,
        [string]$OscdimgPath
    )

    $seedDir = Join-Path $Directory 'seed'
    $seedIso = Join-Path $Directory 'seed.iso'
    New-Item -ItemType Directory -Path $seedDir | Out-Null

    $template = Join-Path (Split-Path -Parent $PSScriptRoot) 'cloud-init/user-data.yaml'
    $userData = (Get-Content -LiteralPath $template -Raw).Replace('__CLONE_NAME__', $Name)
    $userData = $userData.Replace('__ZABBIX_SERVER__', $Server)
    $metaData = "instance-id: $([guid]::NewGuid())`nlocal-hostname: $Name`n"
    $utf8 = [System.Text.UTF8Encoding]::new($false)
    [IO.File]::WriteAllText((Join-Path $seedDir 'meta-data'), $metaData, $utf8)
    [IO.File]::WriteAllText(
        (Join-Path $seedDir 'user-data'), ($userData -replace "`r`n", "`n"), $utf8
    )

    $arguments = '-d -n -lCIDATA "{0}" "{1}"' -f $seedDir, $seedIso
    $process = Start-Process -FilePath $OscdimgPath -ArgumentList $arguments `
        -NoNewWindow -Wait -PassThru
    if ($process.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $seedIso -PathType Leaf)) {
        throw "oscdimg failed. Exit code: $($process.ExitCode)"
    }

    $seedIso
}

Export-ModuleMember -Function New-ExaSeedIso
