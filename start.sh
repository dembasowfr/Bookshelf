#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

echo "=== Starting BookShelf (No Docker - macOS/Linux) ==="

if [ ! -f "$ROOT_DIR/.env" ]; then
  echo "ERROR: .env not found. Run ./setup.sh first." >&2
  exit 1
fi

# Safely load .env without eval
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
export FRONTEND_PORT="${FRONTEND_PORT:-3000}"

PYTHON_UTIL="$(command -v python3.11 || command -v python3)"
parse_port() {
  local url="$1"
  local fallback="$2"
  "$PYTHON_UTIL" -c "import sys, urllib.parse; u = urllib.parse.urlparse(sys.argv[1]); print(u.port or sys.argv[2])" "$url" "$fallback"
}
parse_host() {
  local url="$1"
  local fallback="$2"
  "$PYTHON_UTIL" -c "import sys, urllib.parse; u = urllib.parse.urlparse(sys.argv[1]); print(u.hostname or sys.argv[2])" "$url" "$fallback"
}

PG_HOST="$(parse_host "$DATABASE_URL" "localhost")"
PG_PORT="$(parse_port "$DATABASE_URL" "5433")"
HYBRID_PORT="$(parse_port "$ML_API_URL" "8001")"
EXPRESSION_PORT="$(parse_port "$EXPRESSION_API_URL" "8002")"
EMOTION_PORT="$(parse_port "$EMOTION_API_URL" "8003")"
REVIEWS_PORT="$(parse_port "$REVIEW_API_URL" "8004")"
API_PORT="$PORT"

# Reject leftover Docker hostnames in .env
for var_name in DATABASE_URL ML_API_URL EXPRESSION_API_URL EMOTION_API_URL REVIEW_API_URL VITE_API_BASE_URL; do
  val="${!var_name}"
  if printf '%s' "$val" | grep -qE '(@|//)(db|hybrid|expression|emotion|reviews|backend)(:|/|$)'; then
    echo "ERROR: $var_name ($val) references a Docker hostname. Update .env to use localhost addresses." >&2
    exit 1
  fi
done

# Verify PostgreSQL is reachable
echo "Checking PostgreSQL on ${PG_HOST}:${PG_PORT}..."
if ! "$PYTHON_UTIL" -c "import socket, sys; s = socket.create_connection((sys.argv[1], int(sys.argv[2])), 3); s.close()" "$PG_HOST" "$PG_PORT" 2>/dev/null; then
  echo "ERROR: PostgreSQL is not listening on ${PG_HOST}:${PG_PORT}." >&2
  echo "Start PostgreSQL on port ${PG_PORT} and retry (see RUN-NO-DOCKER.md)." >&2
  exit 1
fi
echo "  PostgreSQL is reachable at ${PG_HOST}:${PG_PORT}"

# Check required ports are free before launching
check_port_free() {
  local port="$1"
  local name="$2"
  if "$PYTHON_UTIL" -c "import socket, sys; s = socket.socket(); s.settimeout(0.5); rc = s.connect_ex(('127.0.0.1', int(sys.argv[1]))); s.close(); sys.exit(0 if rc == 0 else 1)" "$port"; then
    echo "ERROR: Port $port (needed by $name) is already in use." >&2
    echo "Find the process with: lsof -i :$port" >&2
    exit 1
  fi
}

check_port_free "$HYBRID_PORT" "hybrid"
check_port_free "$EXPRESSION_PORT" "expression"
check_port_free "$EMOTION_PORT" "emotion"
check_port_free "$REVIEWS_PORT" "reviews"
check_port_free "$API_PORT" "backend API"
check_port_free "$FRONTEND_PORT" "frontend"

LOG_DIR="$ROOT_DIR/.logs"
mkdir -p "$LOG_DIR"

PIDS=()
cleanup() {
  echo ""
  echo "Stopping BookShelf services..."
  for pid in "${PIDS[@]:-}"; do
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
    fi
  done
  wait 2>/dev/null || true
  echo "All services stopped."
}
trap cleanup EXIT INT TERM

wait_for_http() {
  local name="$1"
  local url="$2"
  local pid="$3"
  local log_file="$4"
  local max_wait="${5:-45}"

  echo -n "Waiting for $name ($url)..."
  local elapsed=0
  while [ "$elapsed" -lt "$max_wait" ]; do
    if ! kill -0 "$pid" 2>/dev/null; then
      echo " FAILED (process exited early)"
      echo "--- Last 25 lines of $log_file ---" >&2
      tail -n 25 "$log_file" >&2 || true
      exit 1
    fi
    if "$PYTHON_UTIL" -c "import sys, urllib.request; r = urllib.request.urlopen(sys.argv[1], timeout=2); sys.exit(0 if r.status < 500 else 1)" "$url" 2>/dev/null; then
      echo " UP"
      return 0
    fi
    echo -n "."
    sleep 1
    elapsed=$((elapsed + 1))
  done

  echo " TIMED OUT after ${max_wait}s"
  echo "--- Last 25 lines of $log_file ---" >&2
  tail -n 25 "$log_file" >&2 || true
  exit 1
}

# ---------------------------------------------------------------------------
# Start services in dependency order:
#   1. hybrid (8001) -> 2. expression (8002) -> 3. emotion (8003)
#   -> 4. reviews (8004) -> 5. backend API (5001) -> 6. frontend (3000)
# ---------------------------------------------------------------------------

start_uvicorn_service() {
  local name="$1"
  local dir="$2"
  local port="$3"
  local url="$4"
  local log_file="$LOG_DIR/${name}.log"
  local venv_py="$dir/.venv/bin/python"

  if [ ! -x "$venv_py" ]; then
    echo "ERROR: Virtual environment missing for $name ($venv_py). Run ./setup.sh first." >&2
    exit 1
  fi

  (
    cd "$dir"
    exec "$venv_py" -m uvicorn app.main:app --host 127.0.0.1 --port "$port"
  ) >"$log_file" 2>&1 &
  local pid=$!
  PIDS+=("$pid")
  wait_for_http "$name" "$url" "$pid" "$log_file" 45
}

start_uvicorn_service "hybrid" "$ROOT_DIR/services/hybrid" "$HYBRID_PORT" "$ML_API_URL/"

# Expression service (Flask)
EXPRESSION_PY="$ROOT_DIR/services/expression/.venv/bin/python"
if [ ! -x "$EXPRESSION_PY" ]; then
  echo "ERROR: Virtual environment missing for expression ($EXPRESSION_PY). Run ./setup.sh first." >&2
  exit 1
fi
(
  cd "$ROOT_DIR/services/expression"
  PORT="$EXPRESSION_PORT" exec "$EXPRESSION_PY" app.py
) >"$LOG_DIR/expression.log" 2>&1 &
EXPRESSION_PID=$!
PIDS+=("$EXPRESSION_PID")
wait_for_http "expression" "$EXPRESSION_API_URL/" "$EXPRESSION_PID" "$LOG_DIR/expression.log" 45

start_uvicorn_service "emotion" "$ROOT_DIR/services/emotion" "$EMOTION_PORT" "$EMOTION_API_URL/"
start_uvicorn_service "reviews" "$ROOT_DIR/services/reviews" "$REVIEWS_PORT" "$REVIEW_API_URL/"

# NestJS API (5001)
if [ ! -f "$ROOT_DIR/backend/dist/main.js" ]; then
  echo "Building backend API..."
  (cd "$ROOT_DIR/backend" && npm run build)
fi
(
  cd "$ROOT_DIR/backend"
  PORT="$API_PORT" exec node dist/main.js
) >"$LOG_DIR/backend.log" 2>&1 &
BACKEND_PID=$!
PIDS+=("$BACKEND_PID")
wait_for_http "backend API" "http://localhost:${API_PORT}/api" "$BACKEND_PID" "$LOG_DIR/backend.log" 45

# React Frontend (3000)
(
  cd "$ROOT_DIR/frontend"
  exec npm run dev -- --host 127.0.0.1 --port "$FRONTEND_PORT"
) >"$LOG_DIR/frontend.log" 2>&1 &
FRONTEND_PID=$!
PIDS+=("$FRONTEND_PID")
wait_for_http "frontend" "http://localhost:${FRONTEND_PORT}" "$FRONTEND_PID" "$LOG_DIR/frontend.log" 45

echo ""
echo "================================================================"
echo "  BookShelf is running (No Docker)"
echo "================================================================"
echo "  Frontend            : http://localhost:${FRONTEND_PORT}"
echo "  Backend API         : http://localhost:${API_PORT}/api"
echo "  PostgreSQL          : ${PG_HOST}:${PG_PORT}/${POSTGRES_DB}"
echo "  Hybrid Recommender  : ${ML_API_URL}"
echo "  Expression Service  : ${EXPRESSION_API_URL}"
echo "  Emotion Mapper      : ${EMOTION_API_URL}"
echo "  Reviews Scraper     : ${REVIEW_API_URL}"
echo "----------------------------------------------------------------"
echo "  Demo login          : ${DEMO_USER_EMAIL:-demo@bookshelf.local} / ${DEMO_USER_PASSWORD:-Demo1234!}"
echo "  Logs directory      : $LOG_DIR"
echo "  Press Ctrl+C to stop all services."
echo "================================================================"

wait
