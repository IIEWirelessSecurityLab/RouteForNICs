Set-Location $PSScriptRoot
$deviceName = "WLAN"

# 从 frpc.ini 读取 server_addr 的 IP 地址
$iniPath = ".\frpc.ini"
$serverAddr = Get-Content $iniPath | Where-Object { $_ -match '^\s*server_addr\s*=\s*([0-9.]+)' }
if (-not $serverAddr) {
    Write-Host "Please config server_addr in $iniPath" -ForegroundColor Red
    exit 1
}

$targetAddress = "$($matches[1])/32"
Write-Host "Remote address is $targetAddress "

$adapter = Get-NetAdapter -Name $deviceName -ErrorAction SilentlyContinue
if (-not $adapter -or $adapter.Status -ne 'Up') {
    Write-Host "$deviceName is not found! Please start $deviceName" -ForegroundColor Red
    exit 1
}

function Confirm-MultipleAdapters {
    param(
        [int]$TimeoutSeconds = 3,
        [string]$DefaultChoice = "Y"
    )
    
    Write-Host "Are there more than 2 NICs? [Y/n] " -NoNewline -ForegroundColor Yellow
    
    $timeout = New-TimeSpan -Seconds $TimeoutSeconds
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $response = $null
    
    while ($stopwatch.Elapsed -lt $timeout -and $response -eq $null) {
        if ($Host.UI.RawUI.KeyAvailable) {
            $key = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
            if ($key.Character -eq "`r") { 
                $response = $DefaultChoice
            } elseif ($key.Character -in @('Y','y','N','n')) {
                $response = $key.Character.ToString().ToUpper()
            }
        }
        Start-Sleep -Milliseconds 100
    }
    
    if ($response -eq $null) {
        $response = $DefaultChoice
        Write-Host $DefaultChoice -ForegroundColor Gray
    } else {
        Write-Host $response -ForegroundColor Gray
    }
    
    return ($response -eq 'Y')
}
$choice = Confirm-MultipleAdapters -TimeoutSeconds 3 -DefaultChoice "Y"

if ($choice) {
    $interfaceIndex = $adapter.InterfaceIndex
    $gateway = Get-NetRoute -InterfaceIndex $interfaceIndex -DestinationPrefix "0.0.0.0/0" -ErrorAction SilentlyContinue

    $gatewayIp = (Get-NetIPConfiguration -InterfaceIndex $interfaceIndex).IPv4DefaultGateway.NextHop

    if ($gateway) {
        Write-Host "Gateway on $deviceName : $($gateway.NextHop)" -ForegroundColor Green
        Write-Host "Updating route configure..."

        $existingRoute = Get-NetRoute -DestinationPrefix $targetAddress -ErrorAction SilentlyContinue
        if ($existingRoute) {
            Remove-NetRoute -DestinationPrefix $targetAddress -Confirm:$false -ErrorAction Stop
            Write-Host "Removed existing route to $targetAddress" -ForegroundColor Yellow
        }

        Get-NetRoute -NextHop $gatewayIp | Remove-NetRoute -Confirm:$false -ErrorAction SilentlyContinue
        Write-Host "$deviceName default route is deleted!" -ForegroundColor Yellow
    } else {
        Write-Host "$deviceName default route is not found! It has benn deleted? " -ForegroundColor Yellow
    }

    if ($gatewayIp) {
        New-NetRoute -DestinationPrefix $targetAddress -InterfaceIndex $interfaceIndex -NextHop $gatewayIp -RouteMetric 1 -ErrorAction Stop
        Write-Host "Added route to $targetAddress via gateway $gatewayIp" -ForegroundColor Green
    }
}
.\frpc.exe -c .\frpc.ini