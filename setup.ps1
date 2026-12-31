$ErrorActionPreference = "Stop"

$RootDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $RootDir

Write-Host "=== BookShelf Setup (No Docker - Windows PowerShell) ===" -ForegroundColor Cyan

# ---------------------------------------------------------------------------
# 1. Locate Python 3.11, Node 18+, npm, and psql
# ---------------------------------------------------------------------------
$PythonCmd = $null
$PythonArgs = @()

if (Get-Command py -ErrorAction SilentlyContinue) {
    try {
        $ver = & py -3.11 -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')" 2>$null
        if ($LASTEXITCODE -eq 0 -and $ver -match "^3\.11") {
            $PythonCmd = "py"
            $PythonArgs = @("-3.11")
        }
    } catch {}
}

if (-not $PythonCmd -and (Get-Command python -ErrorAction SilentlyContinue)) {
    $PythonCmd = "python"
    $PythonArgs = @()
}

if (-not $PythonCmd) {
    Write-Error "Python 3.11 is required. Download from https://www.python.org/downloads/release/python-3119/"
    exit 1
}

$PyVer = & $PythonCmd @PythonArgs -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')"
Write-Host "Using Python: $PythonCmd $($PythonArgs -join ' ') (v$PyVer)"
if ($PyVer -ne "3.11") {
    Write-Warning "Recommended Python version is 3.11 (found $PyVer). Pinned wheels target Python 3.11."
}

if (-not (Get-Command node -ErrorAction SilentlyContinue) -or -not (Get-Command npm -ErrorAction SilentlyContinue)) {
    Write-Error "Node.js 18+ and npm are required. Download from https://nodejs.org/en/download"
    exit 1
}
Write-Host "Using Node: $(node -v), npm: $(npm -v)"

# Auto-detect standard Windows PostgreSQL install folders if psql is not on PATH
if (-not (Get-Command psql -ErrorAction SilentlyContinue)) {
    $PgBins = Get-ChildItem -Path "C:\Program Files\PostgreSQL\*\bin" -Directory -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending
    foreach ($dir in $PgBins) {
        if (Test-Path (Join-Path $dir.FullName "psql.exe")) {
            $env:PATH = "$($dir.FullName);$env:PATH"
            Write-Host "Added PostgreSQL bin directory to PATH for this session: $($dir.FullName)" -ForegroundColor Yellow
            break
        }
    }
}

if (-not (Get-Command psql -ErrorAction SilentlyContinue)) {
    Write-Error "psql.exe was not found on PATH. Install PostgreSQL from https://www.postgresql.org/download/windows/ and add C:\Program Files\PostgreSQL\<version>\bin to PATH."
    exit 1
}
Write-Host "Using psql: $((Get-Command psql).Source)"

# ---------------------------------------------------------------------------
# 2. Ensure .env exists and load variables safely (without overwriting .env)
# ---------------------------------------------------------------------------
$EnvPath = Join-Path $RootDir ".env"
$EnvExamplePath = Join-Path $RootDir ".env.example"

if (-not (Test-Path $EnvPath)) {
    Write-Host "Creating .env from .env.example..."
    Copy-Item $EnvExamplePath $EnvPath
} else {
    Write-Host "Found existing .env (keeping your values)."
}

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

$DbUri = [System.Uri]$env:DATABASE_URL
$PgHost = if ($DbUri.Host) { $DbUri.Host } else { "localhost" }
$PgPort = if ($DbUri.Port -gt 0) { $DbUri.Port } else { 5433 }

# ---------------------------------------------------------------------------
# 3. Create virtual environments and install pinned Python dependencies
# ---------------------------------------------------------------------------
function Setup-PythonService {
    param([string]$ServiceName)

    $SvcDir = Join-Path $RootDir "services\$ServiceName"
    $VenvDir = Join-Path $SvcDir ".venv"
    $VenvPy = Join-Path $VenvDir "Scripts\python.exe"

    Write-Host ""
    Write-Host "--- Setting up Python service: $ServiceName ---" -ForegroundColor Cyan
    if (-not (Test-Path $VenvPy)) {
        & $PythonCmd @PythonArgs -m venv $VenvDir
        if ($LASTEXITCODE -ne 0) { throw "Failed to create venv for $ServiceName" }
    }

    & $VenvPy -m pip install --upgrade pip
    if ($LASTEXITCODE -ne 0) { throw "Failed to upgrade pip for $ServiceName" }

    & $VenvPy -m pip install -r (Join-Path $SvcDir "requirements.txt")
    if ($LASTEXITCODE -ne 0) { throw "Failed to install requirements.txt for $ServiceName" }

    $MlReq = Join-Path $SvcDir "requirements-ml.txt"
    if (Test-Path $MlReq) {
        Write-Host "Installing optional ML dependencies for $ServiceName (best-effort)..."
        $prevPref = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        & $VenvPy -m pip install -r $MlReq
        $mlExit = $LASTEXITCODE
        $ErrorActionPreference = $prevPref
        if ($mlExit -ne 0) {
            Write-Warning "Optional ML dependency (TensorFlow) could not be installed for '$ServiceName'. The service will still start on its port and report the model as unavailable."
        }
    }

    if ($ServiceName -eq "reviews") {
        Write-Host "Pre-downloading NLTK vader_lexicon for reviews service (best-effort)..."
        $prevPref = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        & $VenvPy -c "import nltk; nltk.download('vader_lexicon', quiet=True)"
        $ErrorActionPreference = $prevPref
    }
}

Setup-PythonService "hybrid"
Setup-PythonService "expression"
Setup-PythonService "emotion"
Setup-PythonService "reviews"

# ---------------------------------------------------------------------------
# 4. Install Node.js dependencies and build backend
# ---------------------------------------------------------------------------
Write-Host ""
Write-Host "--- Installing backend dependencies and building API ---" -ForegroundColor Cyan
Push-Location (Join-Path $RootDir "backend")
try {
    npm install
    if ($LASTEXITCODE -ne 0) { throw "Backend npm install failed" }
    npx --no-install prisma generate
    if ($LASTEXITCODE -ne 0) { throw "Prisma generate failed" }
    npm run build
    if ($LASTEXITCODE -ne 0) { throw "Backend build failed" }
} finally {
    Pop-Location
}

Write-Host ""
Write-Host "--- Installing frontend dependencies ---" -ForegroundColor Cyan
Push-Location (Join-Path $RootDir "frontend")
try {
    npm install
    if ($LASTEXITCODE -ne 0) { throw "Frontend npm install failed" }
} finally {
    Pop-Location
}

# ---------------------------------------------------------------------------
# 5. Create PostgreSQL user & database, run migrations, and seed books once
# ---------------------------------------------------------------------------
Write-Host ""
Write-Host "--- Configuring PostgreSQL at ${PgHost}:${PgPort} ---" -ForegroundColor Cyan

if (Get-Command pg_isready -ErrorAction SilentlyContinue) {
    & pg_isready -h $PgHost -p $PgPort | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Error "PostgreSQL is not accepting connections on ${PgHost}:${PgPort}. Start PostgreSQL on port ${PgPort} (see RUN-NO-DOCKER.md) and re-run .\setup.ps1."
        exit 1
    }
}

# Check if target database and user already work
$SavedPgPass = $env:PGPASSWORD
$env:PGPASSWORD = $env:POSTGRES_PASSWORD
$prevPref = $ErrorActionPreference
$ErrorActionPreference = "Continue"
& psql -h $PgHost -p $PgPort -U $env:POSTGRES_USER -d $env:POSTGRES_DB -c "SELECT 1;" 2>$null | Out-Null
$TargetReady = ($LASTEXITCODE -eq 0)
$ErrorActionPreference = $prevPref
$env:PGPASSWORD = $SavedPgPass

if (-not $TargetReady) {
    $PgSuperUser = if ($env:PG_SUPERUSER) { $env:PG_SUPERUSER } else { "postgres" }
    if (-not $env:PGPASSWORD) {
        $sec = Read-Host "Enter PostgreSQL superuser password for '$PgSuperUser' on port $PgPort (leave blank if trust auth)" -AsSecureString
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
        try {
            $env:PGPASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
        } finally {
            [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
        }
    }

    Write-Host "Ensuring PostgreSQL role '$($env:POSTGRES_USER)' and database '$($env:POSTGRES_DB)' exist..."
    $roleSql = "SELECT format('CREATE ROLE %I LOGIN PASSWORD %L', :'target_user', :'target_pass') WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'target_user')\gexec"
    $roleSql | & psql -v ON_ERROR_STOP=1 -h $PgHost -p $PgPort -U $PgSuperUser -d postgres -v "target_user=$($env:POSTGRES_USER)" -v "target_pass=$($env:POSTGRES_PASSWORD)"
    if ($LASTEXITCODE -ne 0) { throw "Failed to create PostgreSQL role '$($env:POSTGRES_USER)'." }

    $dbSql = "SELECT format('CREATE DATABASE %I OWNER %I', :'target_db', :'target_user') WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'target_db')\gexec"
    $dbSql | & psql -v ON_ERROR_STOP=1 -h $PgHost -p $PgPort -U $PgSuperUser -d postgres -v "target_db=$($env:POSTGRES_DB)" -v "target_user=$($env:POSTGRES_USER)"
    if ($LASTEXITCODE -ne 0) { throw "Failed to create PostgreSQL database '$($env:POSTGRES_DB)'." }
} else {
    Write-Host "Role '$($env:POSTGRES_USER)' and database '$($env:POSTGRES_DB)' are already accessible."
}

Write-Host "Running Prisma migrations..."
Push-Location (Join-Path $RootDir "backend")
try {
    npx --no-install prisma migrate deploy
    if ($LASTEXITCODE -ne 0) { throw "Prisma migrate deploy failed" }

    Write-Host "Loading bookshelf-books-seed.sql (runs once if catalogue is empty) and demo account..."
    $env:BOOK_SEED_FILE = Join-Path $RootDir "bookshelf-books-seed.sql"
    node dist\prisma\bootstrap-seed.js
    if ($LASTEXITCODE -ne 0) { throw "Bootstrap seed failed" }
} finally {
    Pop-Location
}

$env:PGPASSWORD = $env:POSTGRES_PASSWORD
$BookCount = & psql -h $PgHost -p $PgPort -U $env:POSTGRES_USER -d $env:POSTGRES_DB -tAc 'SELECT COUNT(*) FROM "Book";' 2>$null
if (-not $BookCount) { $BookCount = "unknown" }

$DemoEmail = if ($env:DEMO_USER_EMAIL) { $env:DEMO_USER_EMAIL } else { "demo@bookshelf.local" }
$DemoPass = if ($env:DEMO_USER_PASSWORD) { $env:DEMO_USER_PASSWORD } else { "Demo1234!" }

Write-Host ""
Write-Host "=== Setup complete ===" -ForegroundColor Green
Write-Host "Books in database : $($BookCount.Trim())"
Write-Host "Demo login        : $DemoEmail / $DemoPass"
Write-Host "Next step         : .\start.ps1"
