import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class ClassifierResult {
  final String category;
  final double confidence;
  final Map<String, double> probabilities;

  const ClassifierResult({
    required this.category,
    required this.confidence,
    required this.probabilities,
  });
}

class ClassifierService {
  static const String _modelPath = 'assets/models/modelo_lpp_f16.tflite';
  static const String _labelsPath = 'assets/models/labels.txt';
  static const int _inputSize = 224;

  Interpreter? _interpreter;
  List<String> _labels = [];
  bool _isLoaded = false;

  bool get isLoaded => _isLoaded;

  Future<void> loadModel() async {
    if (_isLoaded) return;

    _interpreter = await Interpreter.fromAsset(_modelPath);

    final labelsData = await rootBundle.loadString(_labelsPath);
    _labels =
        labelsData.trim().split('\n').map((l) => l.trim()).toList();

    _isLoaded = true;
  }

  ClassifierResult classify(Uint8List imageBytes) {
    if (!_isLoaded || _interpreter == null) {
      throw StateError('Modelo no cargado. Llama loadModel() primero.');
    }

    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) {
      throw ArgumentError('No se pudo decodificar la imagen.');
    }

    final resized = img.copyResize(decoded, width: _inputSize, height: _inputSize);

    // Build input tensor [1, 224, 224, 3] - float32, values 0-255
    // EfficientNet normalizes internally
    var input = List.generate(
      1,
      (_) => List.generate(
        _inputSize,
        (y) => List.generate(
          _inputSize,
          (x) {
            final pixel = resized.getPixel(x, y);
            return [pixel.r.toDouble(), pixel.g.toDouble(), pixel.b.toDouble()];
          },
        ),
      ),
    );

    var output = [List.filled(_labels.length, 0.0)];
    _interpreter!.run(input, output);

    final probs = output[0];
    int maxIdx = 0;
    for (int i = 1; i < probs.length; i++) {
      if (probs[i] > probs[maxIdx]) maxIdx = i;
    }

    final probMap = <String, double>{};
    for (int i = 0; i < _labels.length; i++) {
      probMap[_labels[i]] = probs[i];
    }

    return ClassifierResult(
      category: _labels[maxIdx],
      confidence: probs[maxIdx],
      probabilities: probMap,
    );
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isLoaded = false;
  }
}
