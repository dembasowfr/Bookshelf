# BookShelf Hybrid Recommender API (`services/hybrid`)

FastAPI service serving content-based, collaborative filtering, Bayesian hybrid, and WARP hybrid book recommendations by ISBN.

## Prerequisites

- Python 3.9+
- Four trained pickle artifacts placed in `app/model/` (see **Missing Files** below)

## Installation

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

## Running the Service

```bash
# Local (port 8001)
uvicorn app.main:app --host 0.0.0.0 --port 8001

# Or via Python module entry point (respects PORT env var, default 8001)
python -m app.main

# Docker (maps container port 80 to host port 8001)
docker build -t bookshelf-hybrid .
docker run -d -p 8001:80 bookshelf-hybrid
```

Interactive OpenAPI docs are available at `http://localhost:8001/docs`.

## Endpoints

- `GET /` — health check and model version
- `POST /content-based-recommendation`
- `POST /collaborative-filtering-recommendation`
- `POST /hybrid-bayesian-recommendation`
- `POST /hybrid-warp-recommendation`
- `POST /hybrid-recommendation`

## Missing Files (Absent from Bundle)

`app/model/model.py` loads four binary `.pkl` files at import time; none were included in the text bundles (they were tracked via Git LFS / `.gitignore`):

- `app/model/final_books-dataset-2.0.0.pkl`
- `app/model/content-based-similarity-2.0.0.pkl`
- `app/model/book_isbn_title_user_rating_model-2.0.0.pkl`
- `app/model/collaborative-filtering-simularity-2.0.0.pkl`

To regenerate them from the training notebooks, the Book-Crossing CSV datasets are also required (absent from bundle):

- `recommendations/dataset/bx_10370_books.csv`
- `recommendations/dataset/bx_278860_users.csv`
- `recommendations/dataset/bx_1149781_book_ratings.csv`
