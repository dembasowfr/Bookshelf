#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

echo "=== BookShelf Setup (No Docker - macOS/Linux) ==="

# ---------------------------------------------------------------------------
# 1. Locate Python 3.11, Node 18+, npm, and psql
# ---------------------------------------------------------------------------
PYTHON_BIN=""
if command -v python3.11 >/dev/null 2>&1; then
  PYTHON_BIN="$(command -v python3.11)"
elif command -v python3 >/dev/null 2>&1; then
  PYTHON_BIN="$(command -v python3)"
else
  echo "ERROR: Python 3.11 is required. Download from https://www.python.org/downloads/release/python-3119/" >&2
  exit 1
fi

PY_VER="$("$PYTHON_BIN" -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')"
echo "Using Python: $PYTHON_BIN (v$PY_VER)"
if [ "$PY_VER" != "3.11" ]; then
  echo "WARN: Recommended Python version is 3.11 (found $PY_VER). Pinned wheels target Python 3.11."
fi

if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1; then
  echo "ERROR: Node.js 18+ and npm are required. Download from https://nodejs.org/en/download" >&2
  exit 1
fi
echo "Using Node: $(node -v), npm: $(npm -v)"

# Auto-detect common macOS PostgreSQL bin directories if psql is not on PATH
if ! command -v psql >/dev/null 2>&1; then
  for pg_dir in \
    /opt/homebrew/opt/postgresql@16/bin \
    /opt/homebrew/opt/postgresql@15/bin \
    /opt/homebrew/opt/postgresql@14/bin \
    /opt/homebrew/bin \
    /usr/local/opt/postgresql@16/bin \
    /usr/local/opt/postgresql@15/bin \
    /usr/local/opt/postgresql@14/bin \
    /Applications/Postgres.app/Contents/Versions/latest/bin
  do
    if [ -x "$pg_dir/psql" ]; then
      export PATH="$pg_dir:$PATH"
      echo "Added PostgreSQL bin directory to PATH for this session: $pg_dir"
      break
    fi
  done
fi

if ! command -v psql >/dev/null 2>&1; then
  echo "ERROR: psql was not found on PATH." >&2
  echo "Install PostgreSQL (e.g. 'brew install postgresql@15' or https://www.postgresql.org/download/) and add its bin/ folder to PATH." >&2
  exit 1
fi
echo "Using psql: $(command -v psql) ($(psql --version))"

# ---------------------------------------------------------------------------
# 2. Ensure .env exists and load variables safely (without overwriting .env)
# ---------------------------------------------------------------------------
if [ ! -f "$ROOT_DIR/.env" ]; then
  echo "Creating .env from .env.example..."
  cp "$ROOT_DIR/.env.example" "$ROOT_DIR/.env"
else
  echo "Found existing .env (keeping your values)."
fi

load_env_file() {
  local env_file="$1"
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in
      ''|'#'*) continue ;;
    esac
    if [[ "$line" == *"="* ]]; then
      local key="${line%%=*}"
      local val="${line#*=}"
      key="$(printf '%s' "$key" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
      val="$(printf '%s' "$val" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
      if [[ "$val" =~ ^\".*\"$ ]] || [[ "$val" =~ ^\'.*\'$ ]]; then
        val="${val:1:${#val}-2}"
      fi
      if [[ "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
        export "$key=$val"
      fi
    fi
  done < "$env_file"
}

load_env_file "$ROOT_DIR/.env"

export POSTGRES_USER="${POSTGRES_USER:-bookshelf}"
export POSTGRES_PASSWORD="${POSTGRES_PASSWORD:-bookshelf}"
export POSTGRES_DB="${POSTGRES_DB:-bookshelf}"
export PORT="${PORT:-5001}"
export DATABASE_URL="${DATABASE_URL:-postgresql://${POSTGRES_USER}:${POSTGRES_PASSWORD}@localhost:5433/${POSTGRES_DB}?schema=public}"
export ML_API_URL="${ML_API_URL:-http://localhost:8001}"
export EXPRESSION_API_URL="${EXPRESSION_API_URL:-http://localhost:8002}"
export EMOTION_API_URL="${EMOTION_API_URL:-http://localhost:8003}"
export REVIEW_API_URL="${REVIEW_API_URL:-http://localhost:8004}"
export VITE_API_BASE_URL="${VITE_API_BASE_URL:-http://localhost:5001/api}"

# Parse host and port from DATABASE_URL
PG_HOST="$("$PYTHON_BIN" -c 'import os, urllib.parse; u = urllib.parse.urlparse(os.environ["DATABASE_URL"]); print(u.hostname or "localhost")')"
PG_PORT="$("$PYTHON_BIN" -c 'import os, urllib.parse; u = urllib.parse.urlparse(os.environ["DATABASE_URL"]); print(u.port or 5433)')"

# ---------------------------------------------------------------------------
# 3. Create virtual environments and install pinned Python dependencies
# ---------------------------------------------------------------------------
setup_python_service() {
  local svc_name="$1"
  local svc_dir="$ROOT_DIR/services/$svc_name"
  local venv_dir="$svc_dir/.venv"
  local venv_py="$venv_dir/bin/python"

  echo ""
  echo "--- Setting up Python service: $svc_name ---"
  if [ ! -x "$venv_py" ]; then
    "$PYTHON_BIN" -m venv "$venv_dir"
  fi
  "$venv_py" -m pip install --upgrade pip
  "$venv_py" -m pip install -r "$svc_dir/requirements.txt"

  if [ -f "$svc_dir/requirements-ml.txt" ]; then
    echo "Installing optional ML dependencies for $svc_name (best-effort)..."
    if ! "$venv_py" -m pip install -r "$svc_dir/requirements-ml.txt"; then
      echo "WARN: Optional ML dependency (TensorFlow) could not be installed for '$svc_name'."
      echo "      The service will still start on its port and report the model as unavailable."
    fi
  fi

  if [ "$svc_name" = "reviews" ]; then
    echo "Pre-downloading NLTK vader_lexicon for reviews service (best-effort)..."
    "$venv_py" -c "import nltk; nltk.download('vader_lexicon', quiet=True)" || true
  fi
}

setup_python_service "hybrid"
setup_python_service "expression"
setup_python_service "emotion"
setup_python_service "reviews"

# ---------------------------------------------------------------------------
# 4. Install Node.js dependencies and build backend
# ---------------------------------------------------------------------------
echo ""
echo "--- Installing backend dependencies and building API ---"
(
  cd "$ROOT_DIR/backend"
  npm install
  npx --no-install prisma generate
  npm run build
)

echo ""
echo "--- Installing frontend dependencies ---"
(
  cd "$ROOT_DIR/frontend"
  npm install
)

# ---------------------------------------------------------------------------
# 5. Create PostgreSQL user & database, run migrations, and seed books once
# ---------------------------------------------------------------------------
echo ""
echo "--- Configuring PostgreSQL at ${PG_HOST}:${PG_PORT} ---"

if command -v pg_isready >/dev/null 2>&1; then
  if ! pg_isready -h "$PG_HOST" -p "$PG_PORT" >/dev/null 2>&1; then
    echo "ERROR: PostgreSQL is not accepting connections on ${PG_HOST}:${PG_PORT}." >&2
    echo "Start PostgreSQL on port ${PG_PORT} (see RUN-NO-DOCKER.md) and re-run ./setup.sh." >&2
    exit 1
  fi
fi

# Determine an admin user that can connect to the default 'postgres' database
PG_ADMIN_USER="${PG_SUPERUSER:-}"
if [ -z "$PG_ADMIN_USER" ]; then
  if psql -h "$PG_HOST" -p "$PG_PORT" -U "$USER" -d postgres -c "SELECT 1;" >/dev/null 2>&1; then
    PG_ADMIN_USER="$USER"
  elif psql -h "$PG_HOST" -p "$PG_PORT" -U postgres -d postgres -c "SELECT 1;" >/dev/null 2>&1; then
    PG_ADMIN_USER="postgres"
  elif psql -h "$PG_HOST" -p "$PG_PORT" -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT 1;" >/dev/null 2>&1; then
    PG_ADMIN_USER=""
  else
    PG_ADMIN_USER="postgres"
  fi
fi

if [ -n "$PG_ADMIN_USER" ]; then
  echo "Ensuring PostgreSQL role '$POSTGRES_USER' and database '$POSTGRES_DB' exist..."
  psql -v ON_ERROR_STOP=1 \
    -h "$PG_HOST" -p "$PG_PORT" -U "$PG_ADMIN_USER" -d postgres \
    -v target_user="$POSTGRES_USER" \
    -v target_pass="$POSTGRES_PASSWORD" <<'SQL'
SELECT format('CREATE ROLE %I LOGIN PASSWORD %L', :'target_user', :'target_pass')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'target_user')\gexec
SQL

  psql -v ON_ERROR_STOP=1 \
    -h "$PG_HOST" -p "$PG_PORT" -U "$PG_ADMIN_USER" -d postgres \
    -v target_db="$POSTGRES_DB" \
    -v target_user="$POSTGRES_USER" <<'SQL'
SELECT format('CREATE DATABASE %I OWNER %I', :'target_db', :'target_user')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'target_db')\gexec
SQL
else
  echo "Role '$POSTGRES_USER' and database '$POSTGRES_DB' are already accessible."
fi

echo "Running Prisma migrations..."
(
  cd "$ROOT_DIR/backend"
  npx --no-install prisma migrate deploy
)

echo "Loading bookshelf-books-seed.sql (runs once if catalogue is empty) and demo account..."
(
  cd "$ROOT_DIR/backend"
  BOOK_SEED_FILE="$ROOT_DIR/bookshelf-books-seed.sql" node dist/prisma/bootstrap-seed.js
)

BOOK_COUNT="$(PGPASSWORD="$POSTGRES_PASSWORD" psql -h "$PG_HOST" -p "$PG_PORT" -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc 'SELECT COUNT(*) FROM "Book";' 2>/dev/null || echo "unknown")"

echo ""
echo "=== Setup complete ==="
echo "Books in database : $BOOK_COUNT"
echo "Demo login        : ${DEMO_USER_EMAIL:-demo@bookshelf.local} / ${DEMO_USER_PASSWORD:-Demo1234!}"
echo "Next step         : ./start.sh"
