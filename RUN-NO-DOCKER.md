# Running BookShelf Without Docker (Windows & macOS)

This guide runs the entire BookShelf stack directly on your machine with **no Docker**. (If you prefer Docker Compose, see [`RUN.md`](./RUN.md) — both setups use the same ports and `.env` variables.)

---

## 1. Prerequisites

Install these three tools before running setup:

1. **PostgreSQL 15 or newer (listening on port `5433`)**
   - **Windows:** [PostgreSQL Windows Installer (EDB)](https://www.postgresql.org/download/windows/) — during installation, set the port to **`5433`** and remember the `postgres` superuser password you choose.
   - **macOS:** [Homebrew](https://brew.sh/) (`brew install postgresql@15`) or [Postgres.app](https://postgresapp.com/). To listen on port `5433`:
     - Homebrew: edit `$(brew --prefix)/var/postgresql@15/postgresql.conf`, set `port = 5433`, then run `brew services restart postgresql@15`.
     - Postgres.app: click **Server Settings** → set **Port** to `5433` → click **Start**.
2. **Python 3.11**
   - **Windows & macOS:** [Python 3.11 Downloads](https://www.python.org/downloads/release/python-3119/)
   - On Windows, check **"Add python.exe to PATH"** during installation.
3. **Node.js 18 LTS (or newer)**
   - **Windows & macOS:** [Node.js Downloads](https://nodejs.org/en/download)

---

## 2. Two Commands to Set Up and Start

Open a terminal inside the BookShelf project folder and run these two commands.

### macOS (Terminal)

```bash
./setup.sh
./start.sh
```

> If macOS says `permission denied`, run `chmod +x setup.sh start.sh` once, then run `./setup.sh` and `./start.sh`.

### Windows (PowerShell)

```powershell
.\setup.ps1
.\start.ps1
```

> If PowerShell blocks running scripts, run this once for your user account, then re-run `.\setup.ps1`:
> ```powershell
> Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
> ```

**What `setup` does (safe to re-run anytime):**
- Creates `.env` from `.env.example` if `.env` does not exist yet (never overwrites an existing `.env`).
- Creates an isolated `.venv` inside each of the four Python services and installs pinned Python 3.11 dependencies. (If TensorFlow has no compatible wheel on your machine, setup warns and continues; the expression service still starts and reports the model as unavailable.)
- Installs Node dependencies for `backend/` and `frontend/`, generates the Prisma client, and builds the API.
- Creates the `bookshelf` PostgreSQL user and database if they do not exist, runs all Prisma migrations, loads `bookshelf-books-seed.sql` (2,274 books) **exactly once**, and creates the demo account plus a starter public bookshelf.

**What `start` does:**
- Verifies PostgreSQL is listening on `5433` and checks that no required ports are busy.
- Starts all six services in dependency order, waiting for each to respond before starting the next:
  `hybrid (8001)` → `expression (8002)` → `emotion (8003)` → `reviews (8004)` → `backend API (5001)` → `frontend (3000)`.
- Prints every URL when ready. Press `Ctrl+C` in that terminal to stop all services cleanly.

---

## 3. URLs and Fixed Ports

Every internal URL is read from `.env` (no Docker hostnames are used):

| Service | URL / Address | Env Variable | Role |
| --- | --- | --- | --- |
| Frontend | http://localhost:3000 | `VITE_API_BASE_URL` | React web client |
| Backend API | http://localhost:5001/api | `PORT` | NestJS REST API (all routes under `/api`) |
| PostgreSQL | `localhost:5433` | `DATABASE_URL` | Database `bookshelf` |
| Hybrid Recommender | http://localhost:8001 | `ML_API_URL` | Content + collaborative book recommender |
| Expression Service | http://localhost:8002 | `EXPRESSION_API_URL` | Facial expression classifier (Flask) |
| Emotion Mapper | http://localhost:8003 | `EMOTION_API_URL` | Emotion-to-genre recommender |
| Reviews Scraper | http://localhost:8004 | `REVIEW_API_URL` | Goodreads review scraper + VADER sentiment |

---

## 4. Demo Login

Open **http://localhost:3000** and sign in using the sidebar form:

- **Email:** `demo@bookshelf.local`
- **Password:** `Demo1234!`

You can also click **Sign Up** in the sidebar to create any new account (password must be at least 8 characters). Sessions persist across page refreshes via an `HttpOnly` cookie. Google sign-in stays hidden while `VITE_GOOGLE_CLIENT_ID` is a placeholder.

---

## 5. Troubleshooting

| Problem | Likely Cause | How to Fix |
| --- | --- | --- |
| **Port already in use** (e.g. `Port 5001 is already in use` or `EADDRINUSE`) | Another program or an older BookShelf process is still holding port `3000`, `5001`, `5433`, or `8001`–`8004`. | **macOS:** run `lsof -i :5001` (replace `5001` with the busy port), then `kill <PID>`.<br>**Windows (PowerShell):** run `netstat -ano \| findstr :5001`, then `taskkill /PID <PID> /F`. |
| **`psql` not on PATH** (`psql: command not found` or `psql is not recognized`) | PostgreSQL is installed, but its `bin` folder is not in your shell `PATH`. | **macOS (Homebrew):** add `export PATH="/opt/homebrew/opt/postgresql@15/bin:$PATH"` to `~/.zshrc` and restart Terminal.<br>**macOS (Postgres.app):** run `sudo mkdir -p /etc/paths.d && echo /Applications/Postgres.app/Contents/Versions/latest/bin \| sudo tee /etc/paths.d/postgresapp`.<br>**Windows:** add `C:\Program Files\PostgreSQL\<version>\bin` to System Environment Variables → `Path`, then open a new PowerShell window. |
| **PowerShell refuses to run scripts or activate `.venv`** (`running scripts is disabled on this system`) | Windows PowerShell defaults to `Restricted` execution policy. | Run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` once in PowerShell. Note that `setup.ps1` and `start.ps1` invoke `.venv\Scripts\python.exe` directly, so manual `Activate.ps1` is not needed unless you run Python commands by hand. |
| **Missing model file** (service health shows `"health_check": "DEGRADED"` or recommendations return `503`) | Trained binary files (`.pkl` files for `hybrid` / `emotion`, or `model.h5` for `expression`) are not checked into git, or optional TensorFlow could not install on your platform. | Visit `http://localhost:8001/`, `http://localhost:8002/`, or `http://localhost:8003/` to see the exact `missing_files` or `load_error` JSON. The rest of BookShelf (catalogue, book pages, shelves, sign-up/sign-in) works without them. Drop the `.pkl` files into `services/hybrid/app/model/` or `services/emotion/app/model/`, or `model.h5` into `services/expression/`, then restart `./start.sh` or `.\start.ps1`. |
| **CORS errors** in browser console (`blocked by CORS policy`) | The frontend is opened from an unexpected origin (e.g. a different port or LAN IP) or `VITE_API_BASE_URL` in `.env` does not match `http://localhost:5001/api`. | Always open the app at **`http://localhost:3000`** (or `http://127.0.0.1:3000`) and confirm `.env` has `PORT=5001` and `VITE_API_BASE_URL=http://localhost:5001/api` (no Docker hostnames). Restart `start.sh` / `start.ps1` after editing `.env`. |
| **Database connects, but catalogue has 0 books** | Migrations ran, but `bookshelf-books-seed.sql` was not loaded yet (or `DATABASE_URL` points at a different database/port such as `5432` instead of `5433`). | 1. Confirm `DATABASE_URL` in `.env` points to `localhost:5433/bookshelf`.<br>2. Confirm `bookshelf-books-seed.sql` is at the repo root.<br>3. Re-run `./setup.sh` (macOS) or `.\setup.ps1` (Windows), or run manually from `backend/`: `node dist/prisma/bootstrap-seed.js`.<br>4. Verify count: `psql "postgresql://bookshelf:bookshelf@localhost:5433/bookshelf" -c 'SELECT COUNT(*) FROM "Book";'` (should return `2274`). |
