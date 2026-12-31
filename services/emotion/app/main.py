from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

from app.model.model import (
    get_top_genres,
    recommend,
    __version__ as model_version,
    MODELS_LOADED,
    MISSING_FILES,
    LOAD_ERROR,
)

import os
import uvicorn


app = FastAPI(title="Ohara-Bookshelf Model API", version="2.0.0", description="This is a simple API for the Bookshelf recommendation system according to user emotion ML Model")


class EmotionInput(BaseModel):
    text: str

class RecommendationCountInput(BaseModel):
    count: int

class RecommendationOutput(BaseModel):
    #The recommentation output will be a list of book ISBNs
    books: list

class TopGenresCountInput(BaseModel):
    count: int

class TopGenresOutput(BaseModel):
    genres: list


def ensure_models_loaded():
    if not MODELS_LOADED:
        raise HTTPException(
            status_code=503,
            detail={
                "error": "Emotion recommendation model files are missing or failed to load.",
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


@app.post("/top_genres", response_model=TopGenresOutput)
def top_genres(emotion: EmotionInput, count: TopGenresCountInput):
    ensure_models_loaded()
    #Get the top genres for the given emotion
    top_genres_list = get_top_genres(emotion.text, count.count)
    #Return the list
    return {"genres": top_genres_list}


@app.post("/emotion-based-recommend", response_model=RecommendationOutput)
def emotion_based_recommend(emotion: EmotionInput, count: RecommendationCountInput):
    ensure_models_loaded()
    #Get the recommended books for the given emotion
    recommended_books = recommend(emotion.text, count.count)
    #Return the list
    return {"books": recommended_books}


if __name__ == '__main__':
    uvicorn.run(app, host='0.0.0.0', port=int(os.getenv('PORT', 8003)))



