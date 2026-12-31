# BookShelf Facial Expression API (`services/expression`)

Flask + OpenCV + TensorFlow/Keras service that receives a base64-encoded webcam frame (`POST /process_image`) and classifies the detected face into one of seven expressions (`angry`, `disgust`, `fear`, `happy`, `neutral`, `sad`, `surprised`).

## Prerequisites

- Python 3.8–3.10 (compatible with `tensorflow==2.12.0`)
- System libraries for OpenCV (`libgl1`, `libglib2.0-0` on Linux)
- Trained model weights and Haar cascade XML placed next to `expression.py` (see **Missing Files** below)

## Installation

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

## Running the Service

```bash
# Local (port 8002; respects PORT env var)
python app.py

# Or with Flask CLI on port 8002
FLASK_APP=app.py flask run --host=0.0.0.0 --port=8002

# Docker (container listens on 5000, mapped to host port 8002)
docker build -t bookshelf-expression .
docker run -d -p 8002:5000 bookshelf-expression
```

## Endpoints

- `GET /` — health check (`<h1>Ohara API</h2>`)
- `POST /process_image` — accepts `{ "image": "data:image/webp;base64,..." }` and returns the predicted expression label

## Missing Files (Absent from Bundle)

`expression.py` loads two files relative to its own directory at import time; both were absent from the text bundles:

- `model.h5` — trained CNN weights (can be retrained via `services/expression-training/yuz-ifadesi-algilanma.ipynb`)
- `haarcascade_frontalface_default.xml` — OpenCV frontal face Haar cascade (can be copied from OpenCV's bundled `cv2.data.haarcascades`)
