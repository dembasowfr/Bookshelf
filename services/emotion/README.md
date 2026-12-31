# BookShelf Emotion-to-Genre Recommender API (`services/emotion`)

FastAPI service that maps a user emotion label to top book genres and recommended book ISBNs using survey-derived genre weights.

## Prerequisites

- Python 3.9+
- Two pickle artifacts placed in `app/model/` (see **Missing Files** below)

## Installation

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

## Running the Service

```bash
# Local (port 8003)
uvicorn app.main:app --host 0.0.0.0 --port 8003

# Or via Python module entry point (respects PORT env var, default 8003)
python -m app.main

# Docker (maps container port 80 to host port 8003)
docker build -t bookshelf-emotion .
docker run -d -p 8003:80 bookshelf-emotion
```

Interactive OpenAPI docs are available at `http://localhost:8003/docs`.

## Endpoints

- `GET /` — health check and model version
- `POST /top_genres` — returns top genres for a given emotion
- `POST /emotion-based-recommend` — returns book ISBNs for a given emotion

## Missing Files (Absent from Bundle)

`app/model/model.py` loads two `.pkl` artifacts at import time; both were absent from the text bundles:

- `app/model/books_genres_df-1.0.0.pkl`
- `app/model/genre_weights_df-1.0.0.pkl`

To regenerate them via `recommendations/facial-expression-recommendation.ipynb`, these CSV files are also required (absent from bundle):

- `survey/survey.csv`
- `recommendations/dataset/bx_10370_books.csv`

> Note: `genre_weights_df` only defines columns for `happy`, `sad`, `surprised`, `fear`, `angry`, and `disgust` (not `neutral`). Requesting `neutral` raises a `KeyError` until handled or added to the survey weights.
