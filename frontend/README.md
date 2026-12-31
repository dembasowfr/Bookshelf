# BookShelf Frontend (React + Vite)

Web client for Ohara: BookShelf, built with React 18, TypeScript, Vite 4, Chakra UI, Zustand, and `@react-oauth/google`.

## Prerequisites

- Node.js 18+ and npm
- Running `backend` API (default `http://localhost:8000`)
- A Google OAuth 2.0 Web Client ID with `http://localhost:3000` configured as an Authorised JavaScript Origin

## Environment Variables

Copy `.env.example` to `.env`:

```env
VITE_GOOGLE_CLIENT_ID=your_google_oauth_client_id
VITE_API_BASE_URL=http://localhost:8000
```

## Installation

```bash
cp .env.example .env
npm install
```

## Running the App

```bash
# development server (port 3000)
npm run dev

# type-check + production bundle
npm run build

# preview production bundle
npm run preview
```

The client listens on `http://localhost:3000`.

## Missing Assets

The following binary image/GIF assets are referenced in the source code and `index.html`, but were absent from the text source bundle:

- `public/ohara.png` (referenced in `index.html`)
- `src/shared/assets/images/ohara.png` (imported in `src/components/Card/BookshelfCard.tsx`)
- `src/shared/assets/images/ohara_l.png` (imported in `src/components/Sidebar/Sidebar.tsx`)
- `src/shared/assets/gif/working-chicken.gif` (imported in `src/components/Error/Error.tsx`)
- `src/shared/assets/gif/popcorn.gif` (imported in `src/components/Preloader/Loading.tsx`)

`tsc` passes cleanly, but `vite build` (and rendering those components) requires restoring these five asset files.
