from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from random import randint

from app.model.model import (
    hybrid_based_recommendation_bayesian_approach,
    hybrid_based_recommendation_warp_approach,
    content_based_filtering,
    collaborative_filtering,
    __version__ as model_version,
    MODELS_LOADED,
    MISSING_FILES,
    LOAD_ERROR,
)

import os
import uvicorn


app = FastAPI(title="Ohara-Bookshelf Model API", version="2.0.0", description="This is a simple API for the Bookshelf hybrid recommendation system ML Model")


class BookISBNInput(BaseModel):
    text: str

class RecommendationCountInput(BaseModel):
    count: int

class RecommendationOutput(BaseModel):
    #The recommentation output will be a list of book ISBNs
    books: list


def ensure_models_loaded():
    if not MODELS_LOADED:
        raise HTTPException(
            status_code=503,
            detail={
                "error": "Hybrid recommendation model files are missing or failed to load.",
                "missing_files": MISSING_FILES,
                "load_error": LOAD_ERROR,
            },
        )


@app.get("/")
def home():
    status = "OK" if MODELS_LOADED else "DEGRADED"
    payload = {
        "health_check": status,
        "model_version": model_version,
        "models_loaded": MODELS_LOADED,
        "missing_files": MISSING_FILES,
    }
    if LOAD_ERROR:
        payload["load_error"] = LOAD_ERROR
    return payload


@app.post("/collaborative-filtering-recommendation", response_model=RecommendationOutput)
def collaborative_filtering_recommendation(ISBN: BookISBNInput, NUMBER: RecommendationCountInput):
    ensure_models_loaded()
    #Get collaborative filtering recommendations
    books_collaborative_filtering = collaborative_filtering(ISBN.text, NUMBER.count)
    #Convert the strings to lists
    books_collaborative_filtering = [books_collaborative_filtering]
    #Flatten the books list
    books_collaborative_filtering = [item for sublist in books_collaborative_filtering for item in sublist]
    #Remove duplicates
    books_collaborative_filtering = list(dict.fromkeys(books_collaborative_filtering))
    #Return the list
    return {"books": books_collaborative_filtering}


@app.post("/content-based-recommendation", response_model=RecommendationOutput)
def content_based_recommendation(ISBN: BookISBNInput, NUMBER: RecommendationCountInput):
    ensure_models_loaded()
    #Get content based filtering recommendations
    books_content_based_filtering = content_based_filtering(ISBN.text, NUMBER.count)
    #Convert the strings to lists
    books_content_based_filtering = [books_content_based_filtering]
    #Flatten the books list
    books_content_based_filtering = [item for sublist in books_content_based_filtering for item in sublist]
    #Remove duplicates
    books_content_based_filtering = list(dict.fromkeys(books_content_based_filtering))
    #Return the list
    return {"books": books_content_based_filtering}


@app.post("/hybrid-bayesian-recommendation", response_model=RecommendationOutput)
def hybrid_bayesian_recommendation_api(ISBN: BookISBNInput, NUMBER: RecommendationCountInput):
    ensure_models_loaded()
    try:
        books = hybrid_based_recommendation_bayesian_approach(ISBN.text, NUMBER.count)
        return {"books": books}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/hybrid-warp-recommendation", response_model=RecommendationOutput)
def hybrid_warp_recommendation_api(ISBN: BookISBNInput, NUMBER: RecommendationCountInput):
    ensure_models_loaded()
    try:
        books = hybrid_based_recommendation_warp_approach(ISBN.text, NUMBER.count)
        return {"books": books}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/hybrid-recommendation", response_model=RecommendationOutput)
def hybrid_recommendation(ISBN: BookISBNInput, NUMBER: RecommendationCountInput):
    ensure_models_loaded()
    random_number = randint(1, 2)
    if random_number == 1:
        books = hybrid_based_recommendation_bayesian_approach(ISBN.text, NUMBER.count)
    else:
        books = hybrid_based_recommendation_warp_approach(ISBN.text, NUMBER.count)

    return {"books": books}


if __name__ == '__main__':
    uvicorn.run(app, host='0.0.0.0', port=int(os.getenv('PORT', 8001)))



