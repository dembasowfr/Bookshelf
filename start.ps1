$ErrorActionPreference = "Stop"

$RootDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $RootDir

Write-Host "=== Starting BookShelf (No Docker - Windows PowerShell) ===" -ForegroundColor Cyan

$EnvPath = Join-Path $RootDir ".env"
if (-not (Test-Path $EnvPath)) {
    Write-Error ".env not found. Run .\setup.ps1 first."
    exit 1
}

# Safely load .env
Get-Content $EnvPath | ForEach-Object {
    $line = $_.Trim()
    if (-not $line -or $line.StartsWith("#")) { return }
    $idx = $line.IndexOf("=")
    if ($idx -lt 1) { return }
    $key = $line.Substring(0, $idx).Trim()
    $val = $line.Substring($idx + 1).Trim()
    if (($val.StartsWith('"') -and $val.EndsWith('"')) -or ($val.StartsWith("'") -and $val.EndsWith("'"))) {
        $val = $val.Substring(1, $val.Length - 2)
    }
    if ($key -match "^[A-Za-z_][A-Za-z0-9_]*$") {
        Set-Item -Path "Env:$key" -Value $val
    }
}

if (-not $env:POSTGRES_USER) { $env:POSTGRES_USER = "bookshelf" }
if (-not $env:POSTGRES_PASSWORD) { $env:POSTGRES_PASSWORD = "bookshelf" }
if (-not $env:POSTGRES_DB) { $env:POSTGRES_DB = "bookshelf" }
if (-not $env:PORT) { $env:PORT = "5001" }
if (-not $env:DATABASE_URL) {
    $env:DATABASE_URL = "postgresql://$($env:POSTGRES_USER):$($env:POSTGRES_PASSWORD)@localhost:5433/$($env:POSTGRES_DB)?schema=public"
}
if (-not $env:ML_API_URL) { $env:ML_API_URL = "http://localhost:8001" }
if (-not $env:EXPRESSION_API_URL) { $env:EXPRESSION_API_URL = "http://localhost:8002" }
if (-not $env:EMOTION_API_URL) { $env:EMOTION_API_URL = "http://localhost:8003" }
if (-not $env:REVIEW_API_URL) { $env:REVIEW_API_URL = "http://localhost:8004" }
if (-not $env:VITE_API_BASE_URL) { $env:VITE_API_BASE_URL = "http://localhost:5001/api" }
$FrontendPort = if ($env:FRONTEND_PORT) { [int]$env:FRONTEND_PORT } else { 3000 }

# Reject leftover Docker hostnames in .env
foreach ($varName in @("DATABASE_URL", "ML_API_URL", "EXPRESSION_API_URL", "EMOTION_API_URL", "REVIEW_API_URL", "VITE_API_BASE_URL")) {
    $val = (Get-Item "Env:$varName").Value
    if ($val -match "(@|//)(db|hybrid|expression|emotion|reviews|backend)(:|/|$)") {
        Write-Error "$varName ($val) references a Docker hostname. Update .env to use localhost addresses."
        exit 1
    }
}

function Get-UrlPort {
    param([string]$Url, [int]$Fallback)
    $uri = [System.Uri]$Url
    if ($uri.Port -gt 0) { return $uri.Port }
    return $Fallback
}

$DbUri = [System.Uri]$env:DATABASE_URL
$PgHost = if ($DbUri.Host) { $DbUri.Host } else { "localhost" }
$PgPort = if ($DbUri.Port -gt 0) { $DbUri.Port } else { 5433 }
$HybridPort = Get-UrlPort $env:ML_API_URL 8001
$ExpressionPort = Get-UrlPort $env:EXPRESSION_API_URL 8002
$EmotionPort = Get-UrlPort $env:EMOTION_API_URL 8003
$ReviewsPort = Get-UrlPort $env:REVIEW_API_URL 8004
$ApiPort = [int]$env:PORT

function Test-TcpPort {
    param([string]$TargetHost, [int]$TargetPort)
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $async = $client.BeginConnect($TargetHost, $TargetPort, $null, $null)
        $connected = $async.AsyncWaitHandle.WaitOne(1000, $false)
        if ($connected -and $client.Connected) {
            $client.EndConnect($async)
            $client.Close()
            return $true
        }
        $client.Close()
        return $false
    } catch {
        return $false
    }
}

# Verify PostgreSQL is reachable
Write-Host "Checking PostgreSQL on ${PgHost}:${PgPort}..."
if (-not (Test-TcpPort $PgHost $PgPort)) {
    Write-Error "PostgreSQL is not listening on ${PgHost}:${PgPort}. Start PostgreSQL on port ${PgPort} and retry (see RUN-NO-DOCKER.md)."
    exit 1
}
Write-Host "  PostgreSQL is reachable at ${PgHost}:${PgPort}" -ForegroundColor Green

# Ensure required ports are free
foreach ($entry in @(
    @{ Name = "hybrid"; Port = $HybridPort },
    @{ Name = "expression"; Port = $ExpressionPort },
    @{ Name = "emotion"; Port = $EmotionPort },
    @{ Name = "reviews"; Port = $ReviewsPort },
    @{ Name = "backend API"; Port = $ApiPort },
    @{ Name = "frontend"; Port = $FrontendPort }
)) {
    if (Test-TcpPort "127.0.0.1" $entry.Port) {
        Write-Error "Port $($entry.Port) (needed by $($entry.Name)) is already in use. Inspect with: netstat -ano | findstr :$($entry.Port)"
        exit 1
    }
}

$LogDir = Join-Path $RootDir ".logs"
if (-not (Test-Path $LogDir)) {
    New-Item -ItemType Directory -Path $LogDir | Out-Null
}

$Procs = New-Object System.Collections.Generic.List[System.Diagnostics.Process]

function Stop-AllServices {
    Write-Host ""
    Write-Host "Stopping BookShelf services..." -ForegroundColor Yellow
    foreach ($p in $Procs) {
        try {
            if ($p -and -not $p.HasExited) {
                & taskkill /PID $p.Id /T /F 2>$null | Out-Null
            }
        } catch {}
    }
    Write-Host "All services stopped."
}

function Start-AndWait {
    param(
        [string]$Name,
        [string]$FilePath,
        [string[]]$ArgumentList,
        [string]$WorkingDirectory,
        [string]$HealthUrl,
        [string]$LogBase,
        [int]$TimeoutSec = 45
    )

    $OutLog = Join-Path $LogDir "$LogBase.out.log"
    $ErrLog = Join-Path $LogDir "$LogBase.err.log"

    $proc = Start-Process -FilePath $FilePath `
        -ArgumentList $ArgumentList `
        -WorkingDirectory $WorkingDirectory `
        -RedirectStandardOutput $OutLog `
        -RedirectStandardError $ErrLog `
        -WindowStyle Hidden `
        -PassThru

    $Procs.Add($proc) | Out-Null
    Write-Host -NoNewline "Waiting for $Name ($HealthUrl)..."

    for ($i = 0; $i -lt $TimeoutSec; $i++) {
        if ($proc.HasExited) {
            Write-Host " FAILED (process exited early)" -ForegroundColor Red
            if (Test-Path $ErrLog) {
                Write-Host "--- Last 25 lines of $ErrLog ---" -ForegroundColor Red
                Get-Content $ErrLog -Tail 25
            }
            if (Test-Path $OutLog) {
                Write-Host "--- Last 25 lines of $OutLog ---" -ForegroundColor Yellow
                Get-Content $OutLog -Tail 25
            }
            throw "$Name failed to start."
        }

        try {
            $resp = Invoke-WebRequest -Uri $HealthUrl -UseBasicParsing -TimeoutSec 2
            if ($resp.StatusCode -lt 500) {
                Write-Host " UP" -ForegroundColor Green
                return
            }
        } catch {
            # Keep polling until timeout
        }

        Write-Host -NoNewline "."
        Start-Sleep -Seconds 1
    }

    Write-Host " TIMED OUT after ${TimeoutSec}s" -ForegroundColor Red
    if (Test-Path $ErrLog) { Get-Content $ErrLog -Tail 25 }
    throw "$Name did not respond on $HealthUrl within ${TimeoutSec}s."
}

try {
    # 1. Hybrid Recommender (8001)
    $HybridDir = Join-Path $RootDir "services\hybrid"
    $HybridPy = Join-Path $HybridDir ".venv\Scripts\python.exe"
    if (-not (Test-Path $HybridPy)) { throw "Missing venv for hybrid ($HybridPy). Run .\setup.ps1 first." }
    Start-AndWait -Name "hybrid" -FilePath $HybridPy `
        -ArgumentList @("-m", "uvicorn", "app.main:app", "--host", "127.0.0.1", "--port", "$HybridPort") `
        -WorkingDirectory $HybridDir -HealthUrl "$($env:ML_API_URL)/" -LogBase "hybrid"

    # 2. Expression Service (8002)
    $ExprDir = Join-Path $RootDir "services\expression"
    $ExprPy = Join-Path $ExprDir ".venv\Scripts\python.exe"
    if (-not (Test-Path $ExprPy)) { throw "Missing venv for expression ($ExprPy). Run .\setup.ps1 first." }
    $SavedPort = $env:PORT
    $env:PORT = "$ExpressionPort"
    try {
        Start-AndWait -Name "expression" -FilePath $ExprPy `
            -ArgumentList @("app.py") `
            -WorkingDirectory $ExprDir -HealthUrl "$($env:EXPRESSION_API_URL)/" -LogBase "expression"
    } finally {
        $env:PORT = $SavedPort
    }

    # 3. Emotion Mapper (8003)
    $EmotionDir = Join-Path $RootDir "services\emotion"
    $EmotionPy = Join-Path $EmotionDir ".venv\Scripts\python.exe"
    if (-not (Test-Path $EmotionPy)) { throw "Missing venv for emotion ($EmotionPy). Run .\setup.ps1 first." }
    Start-AndWait -Name "emotion" -FilePath $EmotionPy `
        -ArgumentList @("-m", "uvicorn", "app.main:app", "--host", "127.0.0.1", "--port", "$EmotionPort") `
        -WorkingDirectory $EmotionDir -HealthUrl "$($env:EMOTION_API_URL)/" -LogBase "emotion"

    # 4. Goodreads Reviews (8004)
    $ReviewsDir = Join-Path $RootDir "services\reviews"
    $ReviewsPy = Join-Path $ReviewsDir ".venv\Scripts\python.exe"
    if (-not (Test-Path $ReviewsPy)) { throw "Missing venv for reviews ($ReviewsPy). Run .\setup.ps1 first." }
    Start-AndWait -Name "reviews" -FilePath $ReviewsPy `
        -ArgumentList @("-m", "uvicorn", "app.main:app", "--host", "127.0.0.1", "--port", "$ReviewsPort") `
        -WorkingDirectory $ReviewsDir -HealthUrl "$($env:REVIEW_API_URL)/" -LogBase "reviews"

    # 5. NestJS API (5001)
    $BackendDir = Join-Path $RootDir "backend"
    $BackendEntry = Join-Path $BackendDir "dist\main.js"
    if (-not (Test-Path $BackendEntry)) {
        Write-Host "Building backend API..."
        Push-Location $BackendDir
        try { npm run build } finally { Pop-Location }
    }
    $env:PORT = "$ApiPort"
    Start-AndWait -Name "backend API" -FilePath "node" `
        -ArgumentList @("dist\main.js") `
        -WorkingDirectory $BackendDir -HealthUrl "http://localhost:${ApiPort}/api" -LogBase "backend"

    # 6. React Frontend (3000)
    $FrontendDir = Join-Path $RootDir "frontend"
    $NpmCmd = (Get-Command npm.cmd -ErrorAction SilentlyContinue).Source
    if (-not $NpmCmd) { $NpmCmd = "npm.cmd" }
    Start-AndWait -Name "frontend" -FilePath $NpmCmd `
        -ArgumentList @("run", "dev", "--", "--host", "127.0.0.1", "--port", "$FrontendPort") `
        -WorkingDirectory $FrontendDir -HealthUrl "http://localhost:${FrontendPort}" -LogBase "frontend"

    $DemoEmail = if ($env:DEMO_USER_EMAIL) { $env:DEMO_USER_EMAIL } else { "demo@bookshelf.local" }
    $DemoPass = if ($env:DEMO_USER_PASSWORD) { $env:DEMO_USER_PASSWORD } else { "Demo1234!" }

    Write-Host ""
    Write-Host "================================================================" -ForegroundColor Green
    Write-Host "  BookShelf is running (No Docker)" -ForegroundColor Green
    Write-Host "================================================================" -ForegroundColor Green
    Write-Host "  Frontend            : http://localhost:${FrontendPort}"
    Write-Host "  Backend API         : http://localhost:${ApiPort}/api"
    Write-Host "  PostgreSQL          : ${PgHost}:${PgPort}/$($env:POSTGRES_DB)"
    Write-Host "  Hybrid Recommender  : $($env:ML_API_URL)"
    Write-Host "  Expression Service  : $($env:EXPRESSION_API_URL)"
    Write-Host "  Emotion Mapper      : $($env:EMOTION_API_URL)"
    Write-Host "  Reviews Scraper     : $($env:REVIEW_API_URL)"
    Write-Host "----------------------------------------------------------------"
    Write-Host "  Demo login          : $DemoEmail / $DemoPass"
    Write-Host "  Logs directory      : $LogDir"
    Write-Host "  Press Ctrl+C to stop all services."
    Write-Host "================================================================" -ForegroundColor Green

    while ($true) {
        Start-Sleep -Seconds 2
    }
} finally {
    Stop-AllServices
}
