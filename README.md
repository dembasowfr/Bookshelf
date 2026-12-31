# Ohara: BookShelf

A book-sharing platform with a hybrid recommendation engine (content-based + collaborative filtering via Bayesian/WARP), facial-expression-to-emotion classification, emotion-to-genre recommendations, and Goodreads review scraping with VADER sentiment analysis.

## Quick Start

- **Without Docker (Windows & macOS, using PostgreSQL + Python 3.11 + Node 18):** Follow [`RUN-NO-DOCKER.md`](./RUN-NO-DOCKER.md) (`./setup.sh` then `./start.sh` on macOS, or `.\setup.ps1` then `.\start.ps1` on Windows).
- **With Docker Compose:** Follow [`RUN.md`](./RUN.md) (`docker compose up --build`).

See [`bookshelf-handover-report.md`](./bookshelf-handover-report.md), [`run-report.md`](./run-report.md), and [`no-docker-report.md`](./no-docker-report.md) for architecture and verification reports.

## System Map

| Folder | Role | Runtime | Host Port | Depends On | Notes |
| --- | --- | --- | --- | --- | --- |
| PostgreSQL (`db`) | Relational database | PostgreSQL 15+ | `5433` (`5432` in Docker) | — | Schema managed by Prisma in `backend/prisma/` |
| `services/hybrid/` | Hybrid book recommender (content, collaborative, Bayesian, WARP) | Python 3.11, FastAPI | `8001` (`80` in Docker) | 4 `.pkl` models in `app/model/` | Starts in degraded mode if `.pkl` files are absent |
| `services/expression/` | Facial expression classifier from webcam frame | Python 3.11, Flask, OpenCV, optional TensorFlow | `8002` (`5000` in Docker) | `model.h5`, Haar cascade | Starts in degraded mode if TensorFlow or `model.h5` is absent |
| `services/emotion/` | Emotion-to-genre & book recommender | Python 3.11, FastAPI | `8003` (`80` in Docker) | 2 `.pkl` models in `app/model/` | Starts in degraded mode if `.pkl` files are absent |
| `services/reviews/` | Goodreads review scraper + VADER sentiment | Python 3.11, FastAPI, Selenium 4, NLTK | `8004` (`80` in Docker) | Local Chrome/Chromium + internet | Starts cleanly; scraping returns 503 if Chrome/Goodreads unavailable |
| `services/expression-training/` | Offline CNN training notebook | Python 3.11, Jupyter, TensorFlow | None (offline) | `dataset/icml_face_data.csv` (FER-2013) | Produces `model.h5` for `services/expression/` |
| `backend/` | REST API (`/api/*`), Auth (Email/Password + optional Google OAuth), Prisma ORM | Node.js 18+, NestJS 9, Prisma 4 | `5001` | PostgreSQL, `hybrid`, `expression`, `emotion`, `reviews` | Auto-runs Prisma migrations and idempotent 2,274-book seed |
| `frontend/` | SPA client | Node.js 18+, React 18, Vite 4, Chakra UI | `3000` | `backend` (`http://localhost:5001/api`) | Email/password sign-in in sidebar; Google hidden for placeholder IDs |

## Exact Startup Order

### Option A: Docker Compose

1. Restore the missing binary model artifacts and frontend image assets listed in [`bookshelf-handover-report.md`](./bookshelf-handover-report.md).
2. Export or place your Google OAuth Client ID and secrets in a root `.env` file (`GAUTH_CLIENT_ID`, `VITE_GOOGLE_CLIENT_ID`, `SESSION_SECRET`, `JWT_SECRET`).
3. Start the core stack (`db` → `hybrid`, `expression`, `emotion` → `backend` → `frontend`):
   ```bash
   docker compose up --build
   ```
4. (Optional) Start `services/reviews` locally on host port `8004` (requires Chrome/Chromium):
   ```bash
   cd services/reviews
   python3 -m venv .venv && source .venv/bin/activate
   pip install -r requirements.txt
   uvicorn app.main:app --host 0.0.0.0 --port 8004
   ```
5. Seed the PostgreSQL `Book` table from `ml/dataset/final_books.csv` once obtained.

### Option B: Local Development (Start in This Order)

1. **PostgreSQL (`5433`)**:
   ```bash
   docker compose up -d db
   ```
2. **Hybrid Recommender (`8001`)** *(requires `.pkl` files in `services/hybrid/app/model/`)*:
   ```bash
   cd services/hybrid && pip install -r requirements.txt && uvicorn app.main:app --host 0.0.0.0 --port 8001
   ```
3. **Facial Expression API (`8002`)** *(requires `model.h5` and `haarcascade_frontalface_default.xml`)*:
   ```bash
   cd services/expression && pip install -r requirements.txt && python app.py
   ```
4. **Emotion Mapper (`8003`)** *(requires `.pkl` files in `services/emotion/app/model/`)*:
   ```bash
   cd services/emotion && pip install -r requirements.txt && uvicorn app.main:app --host 0.0.0.0 --port 8003
   ```
5. **Reviews Scraper (`8004`)** *(optional; requires Chrome/Chromium)*:
   ```bash
   cd services/reviews && pip install -r requirements.txt && uvicorn app.main:app --host 0.0.0.0 --port 8004
   ```
6. **Backend API (`8000`)**:
   ```bash
   cd backend
   cp .env.example .env   # fill in GAUTH_CLIENT_ID, SESSION_SECRET, JWT_SECRET
   npm install
   npx prisma generate
   npx prisma migrate deploy
   npm run start:dev
   ```
7. **Frontend Client (`3000`)**:
   ```bash
   cd frontend
   cp .env.example .env   # fill in VITE_GOOGLE_CLIENT_ID matching http://localhost:3000
   npm install
   npm run dev
   ```
