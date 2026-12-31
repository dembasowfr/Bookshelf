# BookShelf Goodreads Reviews & Sentiment API (`services/reviews`)

FastAPI service that scrapes Goodreads book reviews via headless Chrome (Selenium 4) and scores them with NLTK VADER sentiment analysis.

## Prerequisites

- Python 3.9+
- Google Chrome or Chromium installed on the host machine (matching ChromeDriver is fetched automatically via `webdriver-manager`)
- Internet access to `https://www.goodreads.com` and NLTK data download (`vader_lexicon`, downloaded automatically on startup)

## Installation

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

## Running the Service

```bash
# Local (port 8004)
uvicorn app.main:app --host 0.0.0.0 --port 8004

# Or via Python module entry point (respects PORT env var, default 8004)
python -m app.main
```

Interactive OpenAPI docs are available at `http://localhost:8004/docs`.

## Endpoints

- `GET /` — health check and model version
- `POST /book-reviews` — scrapes reviews for a Goodreads book ID (`{ "text": "<book_id>" }`) and attaches VADER sentiment scores
- `POST /book-high-rated-reviews` — returns up to the top 5 highest-rated reviews with sentiment scores

## Known Limitations

- **Not included in root `docker-compose.yml`**: the upstream `Dockerfile` uses `tiangolo/uvicorn-gunicorn-fastapi:python3.9`, which does not include Chrome/Chromium or its system shared libraries. Run this service locally on a host with Chrome installed, or add a headless Chromium base layer if containerizing.
- **Live Goodreads scraping**: Goodreads frequently serves login walls, CAPTCHAs, or updated CSS class names (`ReviewsList`, `ReviewCard`, `TruncatedContent`), which can still cause scraping requests to fail even with Selenium 4 fixed.
