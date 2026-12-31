import logging
import os
import base64

logger = logging.getLogger("bookshelf.expression")

BASE_DIR = os.path.dirname(os.path.abspath(__file__))

HAAR_FILENAME = 'haarcascade_frontalface_default.xml'
MODEL_FILENAME = 'model.h5'

MISSING_FILES = []
LOAD_ERROR = None
MODELS_LOADED = False
face_classifier = None
classifier = None

cv2 = None
np = None
load_model = None
img_to_array = None

_missing_deps = []
try:
    import cv2 as _cv2
    cv2 = _cv2
except ImportError as exc:
    _missing_deps.append(f"opencv-python ({exc})")

try:
    import numpy as _np
    np = _np
except ImportError as exc:
    _missing_deps.append(f"numpy ({exc})")

try:
    from tensorflow.keras.models import load_model as _load_model
    from tensorflow.keras.utils import img_to_array as _img_to_array
    load_model = _load_model
    img_to_array = _img_to_array
except ImportError:
    try:
        from keras.models import load_model as _load_model
        from tensorflow.keras.utils import img_to_array as _img_to_array
        load_model = _load_model
        img_to_array = _img_to_array
    except ImportError as exc:
        _missing_deps.append(f"tensorflow/keras ({exc})")

LOCAL_HAAR_PATH = os.path.join(BASE_DIR, HAAR_FILENAME)
CV2_HAAR_PATH = (
    os.path.join(getattr(getattr(cv2, 'data', None), 'haarcascades', ''), HAAR_FILENAME)
    if cv2 is not None
    else ''
)
HAAR_PATH = LOCAL_HAAR_PATH if os.path.exists(LOCAL_HAAR_PATH) else (
    CV2_HAAR_PATH if CV2_HAAR_PATH and os.path.exists(CV2_HAAR_PATH) else None
)
MODEL_PATH = os.path.join(BASE_DIR, MODEL_FILENAME)

if HAAR_PATH is None:
    MISSING_FILES.append(HAAR_FILENAME)
if not os.path.exists(MODEL_PATH):
    MISSING_FILES.append(MODEL_FILENAME)

if _missing_deps:
    LOAD_ERROR = (
        "Optional ML dependency unavailable: "
        + "; ".join(_missing_deps)
        + ". Facial expression inference is disabled."
    )
    logger.warning("Expression classifier started in DEGRADED mode: %s", LOAD_ERROR)
elif MISSING_FILES:
    logger.warning(
        "Expression classifier started in DEGRADED mode. Missing model file(s) in %s: %s",
        BASE_DIR,
        ", ".join(MISSING_FILES),
    )
else:
    try:
        face_classifier = cv2.CascadeClassifier(HAAR_PATH)
        classifier = load_model(MODEL_PATH)
        MODELS_LOADED = True
    except Exception as exc:
        LOAD_ERROR = str(exc)
        logger.error("Failed to load expression model: %s", exc)

emotion_labels = ['angry', 'disgust', 'fear',
                  'happy', 'neutral', 'sad', 'surprised']


class Expression(object):
    def __init__(self, image_data):
        self.image_data = image_data

    def get_result(self):
        labels = []
        # decode base64 string into bytes
        image = base64.b64decode(self.image_data)
        # convert bytes to numpy array
        nparr = np.frombuffer(image, np.uint8)
        # decode image with OpenCV
        image = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
        gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
        faces = face_classifier.detectMultiScale(gray)

        for (x, y, w, h) in faces:
            cv2.rectangle(image, (x, y), (x+w, y+h), (0, 255, 255), 2)
            roi_gray = gray[y:y+h, x:x+w]
            roi_gray = cv2.resize(roi_gray, (48, 48),
                                  interpolation=cv2.INTER_AREA)

            if np.sum([roi_gray]) != 0:
                roi = roi_gray.astype('float')/255.0
                roi = img_to_array(roi)
                roi = np.expand_dims(roi, axis=0)

                prediction = classifier.predict(roi)[0]
                label = emotion_labels[prediction.argmax()]
                labels.append(label)
            else:
                labels.append('No Faces')

        return labels

