$ErrorActionPreference = 'Stop'

function Invoke-ZabbixApi {
    param([uri]$Uri, [securestring]$Token, [string]$Method, [hashtable]$Parameters)

    $credential = [System.Net.NetworkCredential]::new('', $Token)
    $body = @{
        jsonrpc = '2.0'
        method = $Method
        params = $Parameters
        id = 1
    } | ConvertTo-Json -Depth 10 -Compress

    $response = Invoke-RestMethod -Uri $Uri -Method Post -TimeoutSec 15 `
        -Headers @{ Authorization = "Bearer $($credential.Password)" } `
        -ContentType 'application/json-rpc' -Body $body
    if ($response.error) {
        throw "Zabbix API $Method failed. $($response.error.message) $($response.error.data)"
    }

    $response.result
}

Export-ModuleMember -Function Invoke-ZabbixApi
