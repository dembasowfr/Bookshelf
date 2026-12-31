import os
from expression import Expression, MODELS_LOADED, MISSING_FILES, LOAD_ERROR
from flask import Flask, request, jsonify
from flask_cors import CORS

app = Flask(__name__)
cors = CORS(app)


@app.route('/')
def hello_geek():
    payload = {
        'health_check': 'OK' if MODELS_LOADED else 'DEGRADED',
        'models_loaded': MODELS_LOADED,
        'missing_files': MISSING_FILES,
    }
    if LOAD_ERROR:
        payload['load_error'] = LOAD_ERROR
    return jsonify(payload)


@app.route('/process_image', methods=['POST'])
def process_image():
    if not MODELS_LOADED:
        return jsonify({
            'error': 'Facial expression model files are missing or failed to load.',
            'missing_files': MISSING_FILES,
            'load_error': LOAD_ERROR,
        }), 503

    data = request.get_json(silent=True) or {}
    if 'image' not in data:
        return jsonify({'error': 'no image found'}), 400

    image_data = data['image']
    # remove image header
    image_data = image_data.replace(
        "data:image/webp;base64,", "")

    # process the image
    camera = Expression(image_data)
    result = camera.get_result()
    if not result:
        return jsonify({'error': 'No face detected'}), 422

    return jsonify(result[0])


@app.errorhandler(Exception)
def handle_error(error):
    print(error)
    return jsonify({'error': 'An error occurred: {}'.format(error)}), 500


if __name__ == '__main__':
    app.run(host='0.0.0.0', port=int(os.getenv('PORT', 8002)), debug=False)


