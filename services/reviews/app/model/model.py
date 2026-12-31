import logging
import pandas as pd

import nltk

logger = logging.getLogger("bookshelf.reviews")

### Import the scraper functions
from app.scraper.reviews_scraper import scrape_reviews
from nltk.sentiment import SentimentIntensityAnalyzer

from tqdm import tqdm

VADER_LOADED = False
LOAD_ERROR = None
sia = None

try:
    nltk.data.find('sentiment/vader_lexicon.zip')
except LookupError:
    try:
        nltk.download('vader_lexicon', quiet=True)
    except Exception as exc:
        LOAD_ERROR = f"Unable to download NLTK vader_lexicon: {exc}"
        logger.warning(LOAD_ERROR)

try:
    sia = SentimentIntensityAnalyzer()
    VADER_LOADED = True
except Exception as exc:
    LOAD_ERROR = str(exc)
    logger.warning("Reviews sentiment analyzer unavailable: %s", exc)


## define the model version
__version__ = "1.0.0"


### 1.  Get the book reviews as dataframe
def get_reviews_df(book_id):

    book_show_url = f"https://www.goodreads.com/book/show/{book_id}/reviews"
    # if the book_show_url is not valid, return None

    reviews_df = scrape_reviews(book_show_url)
    if reviews_df is None:
        return None

    return reviews_df

def get_top_reviews(book_id):
    reviews_count = 5
    url = f"https://www.goodreads.com/book/show/{book_id}/reviews"
    reviews_df = scrape_reviews(url)
    if reviews_df is None:
        return None
    if len(reviews_df) < reviews_count:
        return reviews_df.sort_values(by=['rating'], ascending=False)
    return reviews_df.sort_values(by=['rating'], ascending=False).head(reviews_count)

### Make a sentiment analysis for a given text

def get_polarity_scores(text):
   return sia.polarity_scores(text)

    
