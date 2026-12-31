# Running BookShelf

## Start Everything (One Command)

```bash
docker compose up --build
```

No manual step is required after this command. On first start, the backend container automatically runs Prisma migrations, imports all 2,274 books from `bookshelf-books-seed.sql` once, creates the demo account, and creates a starter public bookshelf. Subsequent starts skip re-seeding without duplicating rows or failing.

> If `.env` is absent, copy `.env.example` to `.env` (or let `docker-compose.yml` use its built-in defaults).

## URLs & Ports

| Service | URL / Port | Notes |
| --- | --- | --- |
| Frontend (React + Vite) | http://localhost:3000 | Loads signed out; email/password auth in sidebar |
| Backend API (NestJS) | http://localhost:5001/api | All REST routes under `/api` |
| PostgreSQL 15 | `localhost:5433` | Database `bookshelf` (container port `5432`) |
| Hybrid Recommender (FastAPI) | http://localhost:8001 | `GET /` reports model health & missing files |
| Expression Classifier (Flask) | http://localhost:8002 | `GET /` reports model health & missing files |
| Emotion Mapper (FastAPI) | http://localhost:8003 | `GET /` reports model health & missing files |
| Goodreads Reviews (FastAPI) | http://localhost:8004 | `GET /` reports sentiment analyzer status |

## Demo Login

- **Email:** `demo@bookshelf.local`
- **Password:** `Demo1234!`

You can also register any new account via the **Sign Up** tab in the sidebar (minimum 8-character password). Sessions persist across page refreshes via an `HttpOnly` cookie.

## What Still Does Not Work

- **Hybrid recommendations (`services/hybrid`)**: Starts cleanly in `DEGRADED` mode and returns HTTP `503` on recommendation endpoints because four `.pkl` model files are absent from `services/hybrid/app/model/` (`final_books-dataset-2.0.0.pkl`, `content-based-similarity-2.0.0.pkl`, `book_isbn_title_user_rating_model-2.0.0.pkl`, `collaborative-filtering-simularity-2.0.0.pkl`). Dropping those files into `services/hybrid/app/model/` enables recommendations on restart.
- **Emotion-to-genre recommendations (`services/emotion`)**: Starts cleanly in `DEGRADED` mode and returns HTTP `503` because `books_genres_df-1.0.0.pkl` and `genre_weights_df-1.0.0.pkl` are absent from `services/emotion/app/model/`.
- **Facial expression detection (`services/expression`)**: Starts cleanly in `DEGRADED` mode and returns HTTP `503` because `model.h5` is absent from `services/expression/` (`haarcascade_frontalface_default.xml` falls back to OpenCV's bundled cascade).
- **Goodreads live review scraping (`services/reviews`)**: Starts cleanly, but `POST /book-reviews` returns HTTP `503` unless a Chromium/Chrome browser binary is installed in the container and Goodreads allows headless scraping.
- **Google OAuth sign-in**: Intentionally hidden whenever `VITE_GOOGLE_CLIENT_ID` is empty or a placeholder. Provide a real `*.apps.googleusercontent.com` client ID in both `VITE_GOOGLE_CLIENT_ID` and `GAUTH_CLIENT_ID` to enable it.
- **Legacy cover images & 5 frontend brand assets**: Many book rows reference legacy `http://images.amazon.com/...` URLs that may 404, and 5 binary logo/GIF files (`ohara.png`, `ohara_l.png`, `working-chicken.gif`, `popcorn.gif`) were not present in the source bundles.
