# BookShelf Run Report

## Environment Constraint Observed

Running tooling probes in this workspace showed:

```text
docker: NOT INSTALLED
psql: NOT INSTALLED
postgres: NOT INSTALLED
/usr/bin/python3
pip3: NOT INSTALLED
/usr/local/bin/node
/usr/local/bin/npm
```

Because neither Docker nor PostgreSQL (nor `pip3`/Python ML packages) is installed in this sandbox container, every item that requires running `docker compose up --build` or querying a live PostgreSQL instance is marked **NOT DONE** below, alongside the exact code, build, and local runtime verification that *did* succeed.

---

## Checklist Status

### 1. One command starts everything (`docker compose up --build`, no manual step after it) — **NOT DONE**
- **What was implemented:**
  - Updated `docker-compose.yml` to build and wire all 7 services in one command: `db` (`5433:5432`, Postgres 15 Alpine with `pg_isready` healthcheck), `hybrid` (`8001:80`), `expression` (`8002:5000`), `emotion` (`8003:80`), `reviews` (`8004:80`), `backend` (`5001:5001`, waiting on `db` `service_healthy`), and `frontend` (`3000:3000`).
  - Updated `backend/Dockerfile` (`EXPOSE 5001`, `CMD ["/app/docker-entrypoint.sh"]`) and added `backend/docker-entrypoint.sh` (`npx --no-install prisma migrate deploy`, `node dist/prisma/bootstrap-seed.js`, `exec npm run start:prod`).
  - Upgraded `services/expression/Dockerfile` from EOL `python:3.8-slim-buster` to `python:3.9-slim` (`libgl1`) and updated `services/reviews/Dockerfile` to pre-download NLTK `vader_lexicon`.
- **Observed evidence:**
  - `which docker` returned `docker: NOT INSTALLED`, so `docker compose up --build` could not be executed in this container.
  - `cd backend && npm run build` succeeded (exit 0) and generated `backend/dist/main.js` and `backend/dist/prisma/bootstrap-seed.js`.
  - `cd frontend && npm run build` succeeded (exit 0; `1306 modules transformed`, built in `2.02s`).

### 2. Postgres created and `bookshelf-books-seed.sql` loaded automatically once (2,274 books); second start does not duplicate or fail — **NOT DONE**
- **What was implemented:**
  - Kept `bookshelf-books-seed.sql` completely untouched and mounted it read-only into `backend` in `docker-compose.yml` (`/app/bookshelf-books-seed.sql:ro`).
  - Added Prisma migration `backend/prisma/migrations/20261230000000_add_email_password_auth/migration.sql` (idempotent `ADD COLUMN IF NOT EXISTS` for `email` and `passwordHash`).
  - Created standalone `backend/src/prisma/bootstrap-seed.ts` (compiled to `backend/dist/prisma/bootstrap-seed.js`) which checks `prisma.book.count()`, runs `npx --no-install prisma db execute --file /app/bookshelf-books-seed.sql --schema prisma/schema.prisma` only when count is `0`, and idempotently seeds the demo account (`demo@bookshelf.local`) and one starter public bookshelf (`BookShelf Staff Picks`).
- **Observed evidence:**
  - Verified `bookshelf-books-seed.sql`: `2,711,893` bytes, `2,274` book rows (`gen_random_uuid()::text`), ends with `ON CONFLICT ("isbn") DO NOTHING;`, first row ISBN `0399135782` (`The Kitchen Gods Wife`, Amy Tan).
  - `npx --no-install prisma generate` succeeded (`Generated Prisma Client 4.16.2`) and `nest build` compiled `dist/prisma/bootstrap-seed.js` (`4,176` bytes).
  - Live `prisma migrate deploy`, initial seed, and second-start idempotency check could not run because `postgres`, `psql`, and `docker` are not installed in this sandbox.

### 3. At `localhost:3000` app loads signed out, catalogue lists books with pagination, book page opens, public shelves render, email/password sign-up + sign-in works and survives refresh — **NOT DONE**
- **What was implemented:**
  - Added salted `scryptSync` + `timingSafeEqual` email/password auth in `backend/src/api/auth/` (`POST /api/auth/signup`, `POST /api/auth/signin`, `POST /api/auth/logout`), setting/clearing an `HttpOnly` `bookshelf_token` cookie (`SameSite=Lax` on HTTP localhost, `SameSite=None; Secure` on HTTPS), and extracting JWT from either cookie or Bearer header in `jwt.strategy.ts`.
  - Fixed backend pagination in `books.service.ts`, `bookshelves.service.ts`, and `users.service.ts` (`skip`, clamped `page`/`take`, deterministic ordering, `totalItems` in `Meta`) and reset `currentPage` inside `frontend/src/flux/store/pagination.store.ts` on `setTake`.
  - Added Sign In / Sign Up email+password form in `frontend/src/components/Sidebar/Sidebar.tsx`, fixed `onOpen()` in `frontend/src/App.tsx`, and restored both auth state and profile (`authAPI.fetchUser()` + `userAPI.getMe()`) on mount so sessions survive page refresh.
- **Observed evidence:**
  - Managed frontend dev server at `http://127.0.0.1:3000`:
    - `GET /` → HTTP `200` (HTML contains `<div id="root">`)
    - `GET /books` → HTTP `200` (HTML contains `<div id="root">`)
    - `GET /bookshelves` → HTTP `200` (HTML contains `<div id="root">`)
  - Compiled NestJS backend probed live on `http://127.0.0.1:5001`:
    - `GET /api` → `200 Hello World!`
    - `POST /api/auth/signup` (password `"123"`) → `400 {"statusCode":400,"message":["password must be longer than or equal to 8 characters"],"error":"Bad Request"}`
    - `POST /api/auth/signin` (email `"not-an-email"`) → `400 {"statusCode":400,"message":["email must be an email"],"error":"Bad Request"}`
    - `GET /api/auth/user` (signed out) → `401 {"statusCode":401,"message":"Unauthorized"}`
    - `GET /api/users/me` (signed out) → `401 {"statusCode":401,"message":"Unauthorized"}`
    - `POST /api/auth/logout` → `201 {"ok":true}` with `Set-Cookie: bookshelf_token=; Path=/; Expires=Thu, 01 Jan 1970 00:00:00 GMT; HttpOnly; SameSite=Lax`
    - `GET /api/books?page=1&take=25` → `500 {"statusCode":500,"message":"Internal server error"}` (expected without PostgreSQL running)
  - End-to-end catalogue pagination, book detail loading, public shelf rendering, and live signup/signin persistence across refresh could not be verified against real rows because PostgreSQL is not available in this sandbox.

### 4. Every frontend call reaches the API on `5001` under `/api`; no request goes to a dead port; no raw errors where data should be — **DONE**
- **What was implemented:**
  - `frontend/src/api/index.ts` defaults `VITE_API_BASE_URL` to `http://localhost:5001/api`, strips duplicate `/api`, enables `withCredentials: true`, and removes `localStorage` token storage.
  - Aligned `PORT=5001` and `VITE_API_BASE_URL=http://localhost:5001/api` across `backend/src/main.ts`, `docker-compose.yml`, `.env.example`, `backend/.env.example`, `frontend/.env.example`, and `render.yaml`.
  - Isolated recommendation/review errors in `frontend/src/pages/Book/Book.tsx` and `frontend/src/pages/Bookshelf/Bookshelf.tsx` so missing ML services never wipe out book/shelf data or display raw backend/Axios errors; replaced raw error text with calm empty-state copy.
- **Observed evidence:**
  - `grep -rnE 'localhost:8000|127\.0\.0\.1:8000|:8000' frontend/src backend/src docker-compose.yml .env.example backend/.env.example frontend/.env.example render.yaml` returned `NONE_FOUND`.
  - `GET http://127.0.0.1:3000/frontend/src/api/index.ts` → HTTP `200`, confirmed default `5001/api` (`true`) and `localStorage` (`false`).
  - Live backend probe confirmed NestJS listens on port `5001` with `/api` prefix (`GET /api` → `200`).
  - Root `npm run build` (`compile_applet`) and `tsc --noEmit` (`lint_applet`) both succeeded with 0 errors.

### 5. No Google sign-in with placeholder client ID in `.env` — **DONE**
- **What was implemented:**
  - Added `getGoogleClientId()` and `isGoogleAuthEnabled()` in `frontend/src/shared/utils/auth.ts`, rejecting empty values and placeholders and requiring a valid `*.apps.googleusercontent.com` client ID.
  - Gated `<GoogleOAuthProvider>` in `frontend/src/main.tsx` and `<GoogleLogin>` in `frontend/src/components/Sidebar/Sidebar.tsx` behind `isGoogleAuthEnabled()`.
- **Observed evidence:**
  - Evaluated root `.env`'s `VITE_GOOGLE_CLIENT_ID` against the `*.apps.googleusercontent.com` placeholder check: returned `false`.
  - `GET http://127.0.0.1:3000/frontend/src/shared/utils/auth.ts` → HTTP `200`, confirmed `isGoogleAuthEnabled` exported.
  - `grep` across `frontend/src` verified the only references to `GoogleOAuthProvider` (`main.tsx:22`) and `GoogleLogin` (`Sidebar.tsx:356`) are strictly guarded by `isGoogleAuthEnabled()`, so no Google button renders and no Google OAuth script is loaded when placeholder values are set.

### 6. Python services load repo model files or start cleanly and report what is missing — **DONE**
- **What was implemented:**
  - `services/hybrid/app/model/model.py` & `app/main.py`: guarded loading of all 4 `.pkl` files without changing recommendation algorithms; logs warning on startup; `GET /` returns `health_check: "DEGRADED"`, `models_loaded: false`, `missing_files: [...]`; all 5 POST endpoints return HTTP `503` with the missing filenames.
  - `services/emotion/app/model/model.py` & `app/main.py`: guarded loading of both `.pkl` files without changing emotion/genre algorithms; `GET /` reports `DEGRADED` + `missing_files`; POST endpoints return HTTP `503`.
  - `services/expression/expression.py` & `app.py`: checks local and OpenCV-bundled `haarcascade_frontalface_default.xml` plus `model.h5` without changing prediction logic; `GET /` returns JSON health with `models_loaded` and `missing_files`; `POST /process_image` returns HTTP `503` when missing.
  - `services/reviews/app/model/model.py` & `app/main.py`: guarded NLTK VADER download/load so offline startup never crashes; `GET /` reports `sentiment_loaded`; POST routes return HTTP `503` if Chrome/Goodreads scraping fails and `[]` instead of a string when no reviews exist.
- **Observed evidence:**
  - `python3 -m py_compile` on all 9 Python files across `hybrid`, `emotion`, `expression`, and `reviews` exited `0` (`PY_COMPILE_OK`).
  - Direct Python loader probe confirmed startup succeeds without throwing and reports exact missing files:
    - `HYBRID: {'MODELS_LOADED': False, 'MISSING_FILES': ['final_books-dataset-2.0.0.pkl', 'content-based-similarity-2.0.0.pkl', 'book_isbn_title_user_rating_model-2.0.0.pkl', 'collaborative-filtering-simularity-2.0.0.pkl']}`
    - `EMOTION: {'MODELS_LOADED': False, 'MISSING_FILES': ['books_genres_df-1.0.0.pkl', 'genre_weights_df-1.0.0.pkl']}`
    - `EXPRESSION: {'MODELS_LOADED': False, 'MISSING_FILES': ['haarcascade_frontalface_default.xml', 'model.h5']}`
  - Note: live FastAPI/Flask container HTTP probes require Docker or `pip3` (both absent in this sandbox).

### 7. Short `RUN.md` and `run-report.md` at repo root — **DONE**
- **Observed evidence:**
  - Created `/RUN.md` with the single command (`docker compose up --build`), all 7 service URLs/ports, demo login (`demo@bookshelf.local` / `Demo1234!`), and known limitations.
  - Created `/run-report.md` (this report).

---

## What Is Still Broken and Why

1. **Unverified live Docker Compose + PostgreSQL boot in this sandbox:** `docker`, `postgres`, `psql`, and `pip3` are not installed in this environment. Points 1, 2, and full DB-backed Point 3 must be executed on a machine with Docker Desktop / Docker Engine via `docker compose up --build`.
2. **Missing ML model binary files (genuinely absent from the repo):**
   - `services/hybrid/app/model/`: missing `final_books-dataset-2.0.0.pkl`, `content-based-similarity-2.0.0.pkl`, `book_isbn_title_user_rating_model-2.0.0.pkl`, `collaborative-filtering-simularity-2.0.0.pkl`.
   - `services/emotion/app/model/`: missing `books_genres_df-1.0.0.pkl`, `genre_weights_df-1.0.0.pkl`.
   - `services/expression/`: missing `model.h5` (and local `haarcascade_frontalface_default.xml`, though OpenCV's bundled cascade is used as fallback).
   - Because these binaries are absent, the services start cleanly in `DEGRADED` mode and return HTTP `503` on recommendation/prediction calls until the trained files are placed into those folders.
3. **Goodreads Selenium scraper (`services/reviews`):** The base image (`tiangolo/uvicorn-gunicorn-fastapi:python3.9`) does not ship Google Chrome/Chromium, and Goodreads frequently blocks headless scraping. The service starts cleanly, but `POST /book-reviews` returns HTTP `503` unless Chrome is available and Goodreads permits scraping.
4. **Dead cover URLs & 5 missing frontend binary assets (explicitly out of scope to alter):** Seed rows contain legacy `http://images.amazon.com/...` URLs that often 404, and 5 binary files (`ohara.png`, `ohara_l.png`, `working-chicken.gif`, `popcorn.gif`) were missing from the original bundles (non-destructively resolved to `undefined` in Vite).
