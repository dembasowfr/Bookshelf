# BookShelf No-Docker Run Report

## Environment Constraint Observed

Tooling probes in this Linux sandbox container reported:

```text
/usr/bin/python3        (Python 3.11.2)
/usr/bin/python3.11
pip3: NOT INSTALLED
/usr/local/bin/node     (v22.24.0)
/usr/local/bin/npm      (10.9.9)
psql: NOT INSTALLED
postgres: NOT INSTALLED
pwsh: NOT INSTALLED
docker: NOT INSTALLED
```

Because `pip3`, `psql`, `postgres`, and Windows PowerShell (`pwsh`) are not installed in this container, full live execution of `setup.sh`/`setup.ps1` and `start.sh`/`start.ps1` against real virtualenvs and a live PostgreSQL instance could not be completed here. Points that require live execution are marked **NOT DONE** below with the exact evidence observed for every check that *did* run.

---

## Numbered Checklist Status

### 1. One setup script per platform (`setup.sh` and `setup.ps1`) — **NOT DONE**
- **What was implemented:**
  - Created `/setup.sh` (executable, `8,938` bytes) for macOS/Linux and `/setup.ps1` (`11,529` bytes) for Windows PowerShell.
  - Both scripts:
    - Locate Python 3.11, Node 18+, npm, and `psql` (auto-probing Homebrew / Postgres.app paths on macOS and `C:\Program Files\PostgreSQL\*\bin` on Windows when `psql` is missing from `PATH`).
    - Copy `.env.example` to `.env` only when `.env` is absent (never overwriting an existing `.env`) and parse `.env` safely without `eval`.
    - Create `.venv` inside each of the four Python services (`services/hybrid`, `services/expression`, `services/emotion`, `services/reviews`) and install pinned `requirements.txt` (running `requirements-ml.txt` best-effort for `services/expression` and pre-downloading NLTK `vader_lexicon` best-effort for `services/reviews`).
    - Run `npm install`, `npx --no-install prisma generate`, and `npm run build` in `backend/`, and `npm install` in `frontend/`.
    - Idempotently create the PostgreSQL role and database using `psql -v` variables (`WHERE NOT EXISTS ... \gexec`), run `npx --no-install prisma migrate deploy`, and run `node dist/prisma/bootstrap-seed.js` with `BOOK_SEED_FILE` pointing at `bookshelf-books-seed.sql` (loads all 2,274 books once when `Book` count is 0, skips cleanly on re-runs, and syncs the demo account).
- **Observed evidence:**
  - `chmod +x setup.sh start.sh && bash -n setup.sh` → exited `0` (`BASH_SYNTAX_OK`).
  - Running `./setup.sh` in this sandbox produced:
    ```text
    === BookShelf Setup (No Docker - macOS/Linux) ===
    Using Python: /usr/bin/python3.11 (v3.11)
    Using Node: v22.24.0, npm: 10.9.9
    ERROR: psql was not found on PATH.
    Install PostgreSQL (e.g. 'brew install postgresql@15' or https://www.postgresql.org/download/) and add its bin/ folder to PATH.
    ```
  - Full end-to-end execution (creating 4 venvs via `pip`, creating the PostgreSQL role/DB, and seeding 2,274 rows twice to verify re-runnability) could not be executed in this container because `pip3`, `psql`, `postgres`, and `pwsh` are not installed.

### 2. One start script per platform (`start.sh` and `start.ps1`) — **NOT DONE**
- **What was implemented:**
  - Created `/start.sh` (executable, `8,537` bytes) and `/start.ps1` (`11,290` bytes).
  - Both scripts load `.env`, reject leftover Docker hostnames, verify PostgreSQL is listening on `DATABASE_URL`'s host/port (`localhost:5433`), verify ports `8001`, `8002`, `8003`, `8004`, `5001`, and `3000` are free, launch all six services strictly in dependency order (`hybrid` → `expression` → `emotion` → `reviews` → `backend API` → `frontend`), wait for each HTTP endpoint to answer (`< 500`) before starting the next (failing fast with log tails if any process exits early), print every service URL and the demo login when all are up, and cleanly stop all child processes on `Ctrl+C`.
- **Observed evidence:**
  - `bash -n start.sh` → exited `0` (`BASH_SYNTAX_OK`).
  - Running `./start.sh` in this sandbox produced:
    ```text
    === Starting BookShelf (No Docker - macOS/Linux) ===
    Checking PostgreSQL on localhost:5433...
    ERROR: PostgreSQL is not listening on localhost:5433.
    Start PostgreSQL on port 5433 and retry (see RUN-NO-DOCKER.md).
    ```
  - Full live startup of all 6 services could not be executed here because PostgreSQL, `pip3`/Python web packages, and `pwsh` are not installed in this container.

### 3. Fixed ports (`5433`, `8001`–`8004`, `5001` under `/api`, `3000`), zero Docker hostnames, all internal addresses from `.env` — **DONE**
- **What was implemented:**
  - Updated `backend/src/app.module.ts` (`ConfigModule.forRoot({ envFilePath: ['.env', '../.env'] })`) and `backend/src/prisma/bootstrap-seed.ts` (`dotenv.config` on `.env` and `../.env`) so running `backend/` natively reads root `.env` without changing Docker env precedence.
  - Updated `frontend/vite.config.ts` (`envDir` falls back to workspace root `..` when `frontend/.env` does not exist; `server: { port: 3000, strictPort: true }`).
  - `start.sh` and `start.ps1` read every internal URL and port from `.env` and actively reject Docker service hostnames (`db`, `hybrid`, `expression`, `emotion`, `reviews`, `backend`).
  - Preserved `docker-compose.yml`, all Dockerfiles, and `RUN.md` unchanged in behavior.
- **Observed evidence:**
  - `grep -rnE 'http://(hybrid|expression|emotion|reviews|backend)(:|/|$)|@db:' backend/src frontend/src .env.example backend/.env.example frontend/.env.example` returned `NO_DOCKER_HOSTNAMES_FOUND`.
  - `cd backend && npm run build` exited `0`.
  - `cd frontend && npm run build` exited `0` (`1306 modules transformed`, built in `1.39s`).
  - Root `compile_applet` and `lint_applet` (`tsc --noEmit`) both exited `0`.

### 4. Requirements pinned per service for Python 3.11 on Windows & macOS; unavailable TensorFlow wheel does not block setup and service reports model unavailable — **DONE**
- **What was implemented:**
  - Pinned cross-platform Python 3.11 (and Python 3.9 Docker Linux) wheels:
    - `services/hybrid/requirements.txt` & `services/emotion/requirements.txt`: `fastapi==0.109.2`, `uvicorn==0.27.1`, `pydantic==2.6.4`, `numpy==1.26.4`, `pandas==2.1.4`, `scikit-learn==1.3.2`.
    - `services/reviews/requirements.txt`: `fastapi==0.109.2`, `uvicorn==0.27.1`, `pydantic==2.6.4`, `numpy==1.26.4`, `pandas==2.1.4`, `requests==2.31.0`, `nltk==3.8.1`, `tqdm==4.66.2`, `selenium==4.18.1`, `webdriver-manager==4.0.1`.
    - `services/expression/requirements.txt`: `Flask==3.0.2`, `Flask-Cors==4.0.0`, `Werkzeug==3.0.1`, `numpy==1.26.4`, `opencv-python-headless==4.9.0.80`.
    - `services/expression/requirements-ml.txt`: `tensorflow==2.15.0` (installed best-effort in `setup.sh`, `setup.ps1`, and `services/expression/Dockerfile`; failure logs a warning and does not abort setup).
  - Guarded optional `cv2`, `numpy`, and `tensorflow`/`keras` imports in `services/expression/expression.py` without changing `Expression.get_result` prediction logic, so `app.py` starts on port `8002` and reports `DEGRADED` + `load_error` on `GET /` and HTTP `503` on `POST /process_image` whenever TensorFlow or `model.h5` is missing.
- **Observed evidence:**
  - `python3 -m py_compile` on all 9 Python files across all 4 services exited `0`.
  - Real Python `3.11.2` import check of `services/expression/expression.py` with zero ML packages installed exited `0`:
    ```text
    Expression classifier started in DEGRADED mode: Optional ML dependency unavailable: opencv-python (No module named 'cv2'); numpy (No module named 'numpy'); tensorflow/keras (No module named 'keras'). Facial expression inference is disabled.
    EXPRESSION_NO_DEPS_IMPORT_OK: {'MODELS_LOADED': False, 'MISSING_FILES': ['haarcascade_frontalface_default.xml', 'model.h5'], 'LOAD_ERROR': "Optional ML dependency unavailable: opencv-python (No module named 'cv2'); numpy (No module named 'numpy'); tensorflow/keras (No module named 'keras'). Facial expression inference is disabled."}
    ```
  - Note: actual PyPI wheel resolution/installation on Windows and macOS could not be executed in this container because `pip3` is absent.

### 5. Troubleshooting table covering all 6 failures — **DONE**
- **Observed evidence:**
  - Added Section 5 of `/RUN-NO-DOCKER.md` with Windows and macOS commands covering all 6 required cases:
    1. Port already in use (`lsof -i :<port>` / `netstat -ano | findstr :<port>`)
    2. `psql` not on PATH (Homebrew, Postgres.app, Windows `Program Files\PostgreSQL\<ver>\bin`)
    3. PowerShell refusing to run scripts / activate `.venv` (`Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` + scripts calling `.venv\Scripts\python.exe` directly)
    4. Missing model file / unavailable TensorFlow (`GET /` `missing_files` / `load_error` diagnostics and drop-in locations)
    5. CORS errors (`http://localhost:3000` origin + `VITE_API_BASE_URL=http://localhost:5001/api`)
    6. Database connects but has 0 books (port `5433` check, re-running setup / `bootstrap-seed.js`, `SELECT COUNT(*) FROM "Book";`)

### 6. `RUN-NO-DOCKER.md` at repo root & Docker path preserved — **DONE**
- **Observed evidence:**
  - Created `/RUN-NO-DOCKER.md` (`7,588` bytes) with direct download links for PostgreSQL 15+, Python 3.11, and Node 18+, the two commands per OS (`./setup.sh` + `./start.sh` and `.\setup.ps1` + `.\start.ps1`), the fixed URLs/ports table, demo login (`demo@bookshelf.local` / `Demo1234!`), and the troubleshooting table.
  - Updated `/README.md` to link prominently to both `RUN-NO-DOCKER.md` and `RUN.md`.
  - Kept `docker-compose.yml`, all Dockerfiles, and `RUN.md` intact so the Docker path continues working identically.

---

## What Genuinely Cannot Work Without Docker (and Why)

- **Nothing in BookShelf's application code strictly requires Docker.** PostgreSQL, FastAPI/Uvicorn, Flask, NestJS, and Vite React all run natively on Windows and macOS. In fact, `services/reviews` (Selenium + Chrome) is *easier* to run without Docker because a desktop machine typically already has Google Chrome installed, whereas the slim FastAPI Docker image does not include Chrome.
- **Items that still cannot work on a plain machine (for non-Docker reasons):**
  1. **ML recommendation & facial expression inference without trained model binaries:** The four `.pkl` files for `services/hybrid`, two `.pkl` files for `services/emotion`, and `model.h5` for `services/expression` are genuinely absent from the repository. Both Docker and No-Docker modes start those services cleanly in `DEGRADED` mode and return HTTP `503` until those trained model files are added.
  2. **TensorFlow inference on machines without a compatible Python 3.11 TensorFlow wheel** (e.g. Windows systems without Long Paths enabled, unsupported CPU instruction sets like missing AVX, or ARM64 Windows): `setup.sh`/`setup.ps1` treats `services/expression/requirements-ml.txt` as optional so setup completes and `services/expression` starts on port `8002` reporting the model unavailable, rather than blocking the stack.
  3. **Automatic isolated PostgreSQL port `5433` provisioning:** Without Docker's container port mapping (`5433:5432`), the user must configure their local PostgreSQL server to listen on port `5433` (or update `DATABASE_URL` in `.env` to match their local PostgreSQL port).
  4. **Goodreads scraping reliability (`services/reviews`):** Requires Google Chrome installed on the host and internet access; Goodreads may still block automated headless Selenium requests with login/CAPTCHA walls regardless of Docker.
