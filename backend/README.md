# BookShelf Backend (NestJS API)

REST API for Ohara: BookShelf, built with NestJS 9, Prisma 4, and PostgreSQL. All routes are served under the `/api` prefix.

## Prerequisites

- Node.js 18+ and npm
- PostgreSQL 15+ (or via the root `docker-compose.yml` on port `5433`)
- A `.env` file copied from `.env.example` with valid values for:
  - `PORT` (defaults to `5001` in `src/main.ts`; `.env.example` uses `8000`)
  - `DATABASE_URL`
  - `GAUTH_CLIENT_ID` (Google OAuth 2.0 Client ID matching the frontend origin)
  - `SESSION_SECRET`
  - `JWT_SECRET`
  - `ML_API_URL` (`http://localhost:8001`)
  - `EXPRESSION_API_URL` (`http://localhost:8002`)
  - `EMOTION_API_URL` (`http://localhost:8003`)
  - `REVIEW_API_URL` (`http://localhost:8004`)
  - `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB` (used by PostgreSQL container)

## Installation

```bash
cp .env.example .env
npm install
npx prisma generate
npx prisma migrate deploy
```

## Running the App

```bash
# development (watch mode)
npm run start:dev

# standard start
npm run start

# production build and start
npm run build
npm run start:prod
```

The API listens on `http://localhost:8000/api` (when `PORT=8000`).

## Tests

```bash
# unit tests
npm run test

# test coverage
npm run test:cov
```

## Missing Data / Notes

- No book seed script or `ml/dataset/final_books.csv` (2,274 books) is included in this repository. After running `npx prisma migrate deploy`, the `Book` table starts empty until the catalogue CSV is imported.
- `package.json` includes `pretest:e2e: "npm run db:test:restart"`, but `db:test:restart` is not defined in `package.json`.
