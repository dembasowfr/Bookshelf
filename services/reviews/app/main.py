from fastapi import FastAPI, HTTPException
from pydantic import BaseModel


import os
from app.model.model import (
    get_reviews_df,
    get_top_reviews,
    get_polarity_scores,
    __version__ as model_version,
    VADER_LOADED,
    LOAD_ERROR,
)
import uvicorn


app = FastAPI(
    title="Ohara-Bookshelf BOOK REVIEWS SCRAPER API",
    version="2.0.0",
    description="This is a simple API for scraping book reviews from Goodreads.com, using the book ID."
)


class BookIDInput(BaseModel):
    text: str


class BookReviewsOutput(BaseModel):
    reviews: list


class BookHighRatedReviewsOutput(BaseModel):
    top_reviews: list


@app.get("/")
def home():
    payload = {
        "health_check": "OK" if VADER_LOADED else "DEGRADED",
        "model_version": model_version,
        "sentiment_loaded": VADER_LOADED,
    }
    if LOAD_ERROR:
        payload["load_error"] = LOAD_ERROR
    return payload


@app.post("/book-reviews", response_model=BookReviewsOutput)
def book_reviews(book_id: BookIDInput):
    if not VADER_LOADED:
        raise HTTPException(
            status_code=503,
            detail={"error": "VADER sentiment lexicon is not available.", "load_error": LOAD_ERROR},
        )
    try:
        reviews_df = get_reviews_df(book_id.text)
    except Exception as exc:
        raise HTTPException(
            status_code=503,
            detail=f"Reviews scraper unavailable: {exc}",
        )

    if reviews_df is None or reviews_df.empty:
        return {"reviews": []}
    # Iterate through the reviews_df and add the sentiment analysis results
    for index, row in reviews_df.iterrows():
        polarity_scores = get_polarity_scores(row['text'])
        reviews_df.at[index, 'positivity'] = polarity_scores['pos']
        reviews_df.at[index, 'negativity'] = polarity_scores['neg']
        reviews_df.at[index, 'neutrality'] = polarity_scores['neu']
        reviews_df.at[index, 'compound'] = polarity_scores['compound']

        if polarity_scores['compound'] > 0:
            reviews_df.at[index, 'label'] = 'POSITIVE'
        elif polarity_scores['compound'] < 0:
            reviews_df.at[index, 'label'] = 'NEGATIVE'
        else:
            reviews_df.at[index, 'label'] = 'NEUTRAL'

    reviews_dict = reviews_df.to_dict('records')
    return {"reviews": reviews_dict}


@app.post("/book-high-rated-reviews", response_model=BookHighRatedReviewsOutput)
def book_high_rated_reviews(book_id: BookIDInput):
    if not VADER_LOADED:
        raise HTTPException(
            status_code=503,
            detail={"error": "VADER sentiment lexicon is not available.", "load_error": LOAD_ERROR},
        )
    try:
        high_rated_reviews_df = get_top_reviews(book_id.text)
    except Exception as exc:
        raise HTTPException(
            status_code=503,
            detail=f"Reviews scraper unavailable: {exc}",
        )

    if high_rated_reviews_df is None or high_rated_reviews_df.empty:
        return {"top_reviews": []}
    # Iterate through the reviews_df and add the sentiment analysis results
    for index, row in high_rated_reviews_df.iterrows():
        polarity_scores = get_polarity_scores(row['text'])
        high_rated_reviews_df.at[index, 'positivity'] = polarity_scores['pos']
        high_rated_reviews_df.at[index, 'negativity'] = polarity_scores['neg']
        high_rated_reviews_df.at[index, 'neutrality'] = polarity_scores['neu']
        high_rated_reviews_df.at[index, 'compound'] = polarity_scores['compound']

        if polarity_scores['compound'] > 0:
            high_rated_reviews_df.at[index, 'label'] = 'POSITIVE'
        elif polarity_scores['compound'] < 0:
            high_rated_reviews_df.at[index, 'label'] = 'NEGATIVE'
        else:
            high_rated_reviews_df.at[index, 'label'] = 'NEUTRAL'

    high_rated_reviews_df = high_rated_reviews_df.to_dict('records')
    return {"top_reviews": high_rated_reviews_df}


if __name__ == '__main__':
    uvicorn.run(app, host='0.0.0.0', port=int(os.getenv('PORT', 8004)))


