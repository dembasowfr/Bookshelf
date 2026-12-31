# BookShelf Handover Report

This report documents the rebuilt **Ohara: BookShelf** repository reconstructed verbatim from the three plain-text source bundles, the minimal fixes applied for the ten known defects, how to run every service locally and via Docker Compose, and a complete accounting of what still will not run afterwards and why.

---

## 1. Project Map

| Service / Folder | Runtime & Framework | Port (Host / Container) | External Requirements | Depends On |
| --- | --- | --- | --- | --- |
| `db` (PostgreSQL) | PostgreSQL 15 (`postgres:15-alpine`) | `5433` / `5432` | `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB` | None |
| `backend/` | Node.js 18+, NestJS 9, Prisma 4 | `8000` / `8000` (code default `5001` if `PORT` unset; routes under `/api`) | `.env` with `DATABASE_URL`, `GAUTH_CLIENT_ID`, `SESSION_SECRET`, `JWT_SECRET`, `ML_API_URL`, `EMOTION_API_URL`, `EXPRESSION_API_URL`, `REVIEW_API_URL`, `PORT` | PostgreSQL, `services/hybrid`, `services/emotion`, `services/expression`, `services/reviews` |
| `frontend/` | Node.js 18+, React 18, TypeScript 5, Vite 4, Chakra UI | `3000` / `3000` | `.env` with `VITE_API_BASE_URL`, `VITE_GOOGLE_CLIENT_ID` (with origin `http://localhost:3000`); 5 binary image/GIF assets | `backend/` |
| `services/hybrid/` | Python 3.9+, FastAPI, scikit-learn, pandas | `8001` / `80` | 4 `.pkl` files in `app/model/` | None |
| `services/expression/` | Python 3.8–3.10, Flask 2.2, OpenCV 4.7, TensorFlow 2.12 | `8002` / `5000` | `model.h5`, `haarcascade_frontalface_default.xml`, OpenCV OS libs | None |
| `services/emotion/` | Python 3.9+, FastAPI, scikit-learn, pandas | `8003` / `80` | 2 `.pkl` files in `app/model/` | None |
| `services/reviews/` | Python 3.9+, FastAPI, Selenium 4, NLTK VADER | `8004` / `80` (host-only recommended) | Local Chrome/Chromium, internet access to Goodreads, NLTK `vader_lexicon` | None (external Goodreads site) |
| `services/expression-training/` | Python 3.8–3.10, Jupyter Notebook, TensorFlow 2.12 | None (offline training notebook) | Kaggle FER-2013 CSV at `dataset/icml_face_data.csv` | Produces `model.h5` for `services/expression/` |

---

## 2. Exact Local Command Sequence & Docker Compose

### Local Startup Sequence (in dependency order)

```bash
# 1. PostgreSQL (port 5433)
docker compose up -d db

# 2. Hybrid recommender (port 8001) — requires 4 .pkl files in services/hybrid/app/model/
cd services/hybrid
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8001

# 3. Facial expression classifier (port 8002) — requires model.h5 + haarcascade_frontalface_default.xml
cd services/expression
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
python app.py

# 4. Emotion-to-genre mapper (port 8003) — requires 2 .pkl files in services/emotion/app/model/
cd services/emotion
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8003

# 5. Goodreads reviews scraper (port 8004, optional) — requires local Google Chrome/Chromium
cd services/reviews
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8004

# 6. NestJS backend API (port 8000)
cd backend
cp .env.example .env   # populate GAUTH_CLIENT_ID, SESSION_SECRET, JWT_SECRET
npm install
npx prisma generate
npx prisma migrate deploy
npm run build
npm run start:dev      # or: npm run start:prod

# 7. React frontend client (port 3000)
cd frontend
cp .env.example .env   # populate VITE_GOOGLE_CLIENT_ID (origin http://localhost:3000)
npm install
npm run dev
```

### Single-Command Docker Compose

The root [`docker-compose.yml`](./docker-compose.yml) wires `db` (`5433:5432`), `hybrid` (`8001:80`), `expression` (`8002:5000`), `emotion` (`8003:80`), `backend` (`8000:8000`), and `frontend` (`3000:3000`):

```bash
GAUTH_CLIENT_ID=<your-client-id> \
VITE_GOOGLE_CLIENT_ID=<your-client-id> \
SESSION_SECRET=<random-secret> \
JWT_SECRET=<random-secret> \
docker compose up --build
```

- `backend` connects internally via Docker DNS (`db:5432`, `http://hybrid:80`, `http://expression:5000`, `http://emotion:80`) and bridges to host-run `services/reviews` via `http://host.docker.internal:8004`.
- `services/reviews` is intentionally excluded from `docker-compose.yml` because its base image (`tiangolo/uvicorn-gunicorn-fastapi:python3.9`) does not ship Chrome/Chromium. `services/expression-training` is an offline Jupyter notebook.

---

## 3. Minimal Fixes Applied (Defects 1–10)

### Defect 1 — `services/hybrid/requirements.txt` invalid syntax & UTF-16 corruption
- **Root cause**: `services/hybrid/requirements.txt` had `fastapi>0=70.0` on line 3. Additionally, all three FastAPI `requirements.txt` files (`services/hybrid`, `services/emotion`, `services/reviews`) were encoded as UTF-16 LE with BOM replacement bytes and interleaved null bytes (`\x00`), causing `pip install -r` to reject them.
- **Minimal fix**:
  - Rewrote `services/hybrid/requirements.txt` as clean UTF-8 and corrected line 3 to `fastapi>=0.70.0`.
  - Rewrote `services/emotion/requirements.txt` and `services/reviews/requirements.txt` as clean UTF-8 (pinning `selenium>=4.0.0` in `services/reviews/requirements.txt`).
  - Added `services/expression-training/requirements.txt` derived directly from the imports in `yuz-ifadesi-algilanma.ipynb`.

### Defect 2 — `backend/README.md` references nonexistent scripts
- **Root cause**: `backend/README.md` instructed running `npm start:init:dev` and `npm run start:prod`, neither of which existed in `backend/package.json`.
- **Minimal fix**:
  - Added `"start:prod": "node dist/main"` to `backend/package.json`.
  - Rewrote `backend/README.md` to document the real install/migration/start flow (`npm install`, `npx prisma generate`, `npx prisma migrate deploy`, `npm run start:dev`, `npm run build`, `npm run start:prod`) and removed `npm start:init:dev`.

### Defect 3 — `frontend` `npm run build` fails `tsc` with 9 TypeScript errors
- **Minimal fixes across 5 files** (zero architectural changes):
  1. `frontend/src/components/NotFound/NotFound.tsx`: removed unused `import React from 'react';` (1 error under `noUnusedLocals`).
  2. `frontend/src/pages/Dashboard/components/DashboardSection/DashboardSection.tsx`: removed unused `import React from 'react';` (1 error under `noUnusedLocals`).
  3. `frontend/src/flux/store/user.store.ts`: imported `Expression` and added `expression: Expression.neutral` to `initialUser` (1 error: missing required property `expression` on `IUser`).
  4. `frontend/src/pages/Profile/components/Modal/BookshelfFormModal.tsx`: changed `let timeoutId: NodeJS.Timeout;` to `let timeoutId: ReturnType<typeof setTimeout>;` (1 error: `Cannot find namespace 'NodeJS'`).
  5. `frontend/src/api/user.api.ts`: imported `IMeta` and updated `findUsers` return type from `AxiosResponse<IUser[]>` to `AxiosResponse<{ data: IUserProfile[]; meta: IMeta }>` (resolves all 5 `data`/`meta` errors in `frontend/src/pages/Users/Users.tsx`).

### Defect 4 — `services/reviews` Selenium 3 vs Selenium 4 crash (HTTP 500 on every scrape)
- **Root cause**: `services/reviews/app/scraper/reviews_scraper.py` called `webdriver.Chrome(ChromeDriverManager().install(), options=options)`, which is Selenium 3 syntax and raises `TypeError` / `AttributeError` under Selenium 4.
- **Minimal fix**:
  - Imported `Service` from `selenium.webdriver.chrome.service` and changed line 29 to:
    `driver = webdriver.Chrome(service=Service(ChromeDriverManager().install()), options=options)`
  - Also aligned package imports (`app.model.model` / `app.scraper.reviews_scraper`) and default port (`8004`) in `services/reviews/app/main.py` and `services/reviews/app/model/model.py` so the service starts cleanly from `services/reviews/`.

### Defect 5 — `hybrid-recommendation-models` missing `final_books.pkl` & `similarity-0.1.0.pkl`
- **Status**: The obsolete 0.1.0 `hybrid-recommendation-models` repository was not included in the three bundles. Only the active 2.0.0 implementation (`hybrid-recomendation-2.0.0`) is present and mapped to `services/hybrid/`. No legacy code was invented or restored.

### Defect 6 — `services/expression` loads `model.h5` and Haar cascade relative to `os.getcwd()`
- **Root cause**: `services/expression/expression.py` used `os.path.join(os.getcwd(), ...)`, failing whenever started outside `services/expression/`.
- **Minimal fix**:
  - Defined `BASE_DIR = os.path.dirname(os.path.abspath(__file__))` in `services/expression/expression.py` and loaded `haarcascade_frontalface_default.xml` and `model.h5` relative to `BASE_DIR`.
  - Updated `services/expression/app.py` to listen on `0.0.0.0` with `int(os.getenv('PORT', 8002))` for local runs while keeping port `5000` in `Dockerfile` (`8002:5000`).

### Defect 7 — `goodreads-book-reviews-scraper` has no code on its default branch (code is on `master`)
- **Status**: Not included in the three bundles. The active FastAPI reviews scraper is `services/reviews/` (rebuilt from `reviews-scraping-text-mining-2.0.0`). If the standalone scraper repo is ever needed, check out its `master` branch separately.

### Defect 8 — Missing `.env` / environment templates
- **Minimal fix**:
  - Verified and completed `.env.example` in every service directory (`backend/.env.example`, `frontend/.env.example`, `services/hybrid/.env.example`, `services/emotion/.env.example`, `services/reviews/.env.example`, `services/expression/.env.example`, `services/expression-training/.env.example`) with all required variable names and zero secrets.
  - `backend/.env.example` explicitly lists all 9 required backend variables (`PORT`, `DATABASE_URL`, `GAUTH_CLIENT_ID`, `SESSION_SECRET`, `JWT_SECRET`, `ML_API_URL`, `EMOTION_API_URL`, `EXPRESSION_API_URL`, `REVIEW_API_URL`) plus PostgreSQL variables (`POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`).

### Defect 9 — Empty PostgreSQL catalogue (missing `ml/dataset/final_books.csv`, 2,274 books)
- **Status**: Neither `ml/dataset/final_books.csv`, the `ml/` notebooks, the shipped PostgreSQL `pgdata` directory, nor a Prisma seed script were included in the three bundles (`csv-parser` is installed in `backend/package.json`, but no seed script exists in `backend/src/` or `backend/prisma/`).
- **Required manual step**: Obtain `ml/dataset/final_books.csv` from the original repository and import its 2,274 rows into the Prisma `Book` table (columns: `isbn`, `title`, `author`, `year_of_publication`, `publisher`, `image_url_s`, `image_url_m`, `image_url_l`, `description`, `genres`, `book_path`) after running `npx prisma migrate deploy`.

### Defect 10 — Google OAuth Client ID and Authorised JavaScript Origin
- **Status**: Cannot be provisioned in source control.
- **Required manual step**: Create a Google Cloud OAuth 2.0 Web Client ID, add `http://localhost:3000` (and any deployment URL) to **Authorised JavaScript origins**, and set the same Client ID in both `backend/.env` (`GAUTH_CLIENT_ID`) and `frontend/.env` (`VITE_GOOGLE_CLIENT_ID`).

---

## 4. What Still Will Not Run After These Fixes — And Why

Even after applying all minimal code and manifest fixes above, the following components **cannot run end-to-end** without restoring missing binary artifacts, external datasets, and credentials — or addressing latent contract bugs intentionally left untouched to avoid rewriting application logic:

### A. Missing Binary Model Weights & Datasets (Absent from Bundles)
1. **`services/hybrid` fails on startup (`FileNotFoundError`)** until these 4 Git-LFS/gitignored pickle files are placed in `services/hybrid/app/model/`:
   - `final_books-dataset-2.0.0.pkl`
   - `content-based-similarity-2.0.0.pkl`
   - `book_isbn_title_user_rating_model-2.0.0.pkl`
   - `collaborative-filtering-simularity-2.0.0.pkl`
   - *(The source CSVs to regenerate them — `bx_10370_books.csv`, `bx_278860_users.csv`, `bx_1149781_book_ratings.csv` — and the content-based notebook are also absent.)*
2. **`services/emotion` fails on startup (`FileNotFoundError`)** until these 2 pickle files are placed in `services/emotion/app/model/`:
   - `books_genres_df-1.0.0.pkl`
   - `genre_weights_df-1.0.0.pkl`
   - *(Regenerating them requires `survey/survey.csv` and `recommendations/dataset/bx_10370_books.csv`, both absent.)*
3. **`services/expression` fails on startup (`OSError` / empty cascade)** until these 2 files are placed in `services/expression/`:
   - `model.h5` (trained CNN weights)
   - `haarcascade_frontalface_default.xml` (can be copied from OpenCV's `cv2.data.haarcascades`)
4. **`services/expression-training` notebook fails at cell 5 (`FileNotFoundError`)** until Kaggle's FER-2013 CSV is placed at `services/expression-training/dataset/icml_face_data.csv` (and `docs/{happy.png, neutral.png, matrix.png}` are missing for README rendering).
5. **`frontend` `vite build` fails on Rollup asset resolution** (even though `tsc` now passes cleanly) because 4 static ES imports reference binary image/GIF files absent from the bundle (plus 1 favicon in `index.html`):
   - `frontend/public/ohara.png`
   - `frontend/src/shared/assets/images/ohara.png` (`BookshelfCard.tsx`)
   - `frontend/src/shared/assets/images/ohara_l.png` (`Sidebar.tsx`)
   - `frontend/src/shared/assets/gif/working-chicken.gif` (`Error.tsx`)
   - `frontend/src/shared/assets/gif/popcorn.gif` (`Loading.tsx`)
6. **Empty book catalogue in PostgreSQL**: `ml/dataset/final_books.csv` (2,274 books) and a seed script are absent. Backend starts and serves `/api/*`, but book listing and ISBN resolution return empty arrays until the `Book` table is populated.
7. **Google sign-in**: fails until a valid Google OAuth Client ID with `http://localhost:3000` as an Authorised JavaScript Origin is configured in both `backend/.env` and `frontend/.env`.

### B. External & Container Runtime Limitations
8. **`services/reviews` in Docker and against live Goodreads**:
   - Its `Dockerfile` (`tiangolo/uvicorn-gunicorn-fastapi:python3.9`) lacks Chrome/Chromium, so it must run on a host with Chrome installed (or have Chromium added to the image).
   - Live scraping of `https://www.goodreads.com/book/show/<id>/reviews` is fragile against Goodreads login walls, bot protection, and DOM class changes (`ReviewsList`, `ReviewCard`, `TruncatedContent`).

### C. Latent Cross-Service Contract Bugs Observed (Not Altered Per Minimal-Fix Scope)
9. **`services/emotion` lacks a `neutral` column**: `backend` defaults every new user to `expression: 'neutral'` (and `services/expression` can predict `'neutral'`), but `genre_weights_df` only defines columns for `happy`, `sad`, `surprised`, `fear`, `angry`, and `disgust` — requesting `neutral` raises `KeyError: 'neutral'`.
10. **`surprise` vs `surprised` enum mismatch**: `backend/src/common/type.ts` defines `Expression.SURPRISE = 'surprise'`, whereas Prisma (`schema.prisma`), `frontend`, `services/expression`, and `services/emotion` all use `'surprised'`.
11. **`services/expression` response shape & empty-face crash**: `services/expression/app.py` returns `jsonify(result[0])` (a bare JSON string, and raises `IndexError` if no face is detected; it also only strips `data:image/webp;base64,`), whereas `backend/src/api/ml/ml.service.ts` types the response as `EmotionResponse` (`{ emotion: Expression }`).
12. **Backend pagination bugs**: `backend/src/api/books/books.service.ts` omits `skip` in `findAll` (always returns page 1) and returns `meta.total`, whereas `frontend` reads `meta.totalItems`.
13. **Missing e2e DB reset script**: `backend/package.json` defines `pretest:e2e: "npm run db:test:restart"`, but `db:test:restart` does not exist.
