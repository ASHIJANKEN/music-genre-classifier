import 'package:flutter/foundation.dart';
import '../services/music_classifier.dart';
import '../services/cloud_api_classifier.dart';
import '../services/platform_classifier_factory.dart';
import '../models/genre_classification.dart';

class ModelProvider extends ChangeNotifier {
  MusicClassifier? _currentClassifier;
  bool _isInitialized = false;
  String _selectedModelType = 'tensorflow_lite';
  GenreClassification? _lastClassification;
  bool _isClassifying = false;
  String? _error;

  MusicClassifier? get currentClassifier => _currentClassifier;
  bool get isInitialized => _isInitialized;
  String get selectedModelType => _selectedModelType;
  GenreClassification? get lastClassification => _lastClassification;
  bool get isClassifying => _isClassifying;
  String? get error => _error;

  List<String> get availableModels => [
    'tensorflow_lite',
    'cloud_api',
  ];

  String getModelDisplayName(String modelType) {
    switch (modelType) {
      case 'tensorflow_lite':
        return kIsWeb ? 'Web Mock Classifier' : 'TensorFlow Lite (Local)';
      case 'cloud_api':
        return 'Cloud API (Online)';
      default:
        return 'Unknown Model';
    }
  }

  Future<void> initializeModel([String? modelType]) async {
    try {
      _error = null;
      _isInitialized = false;
      notifyListeners();

      if (modelType != null) {
        _selectedModelType = modelType;
      }

      await _currentClassifier?.dispose();

      switch (_selectedModelType) {
        case 'tensorflow_lite':
          _currentClassifier = createTensorFlowLiteClassifier();
          break;
        case 'cloud_api':
          _currentClassifier = CloudAPIClassifier(
            apiEndpoint: 'https://api.example.com/classify',
            apiKey: 'your-api-key-here',
          );
          break;
        default:
          throw Exception('Unknown model type: $_selectedModelType');
      }

      await _currentClassifier!.initialize();
      _isInitialized = true;
      notifyListeners();
    } catch (e) {
      _error = 'Failed to initialize model: $e';
      _isInitialized = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> switchModel(String modelType) async {
    if (modelType == _selectedModelType) return;
    
    _selectedModelType = modelType;
    await initializeModel();
  }

  Future<GenreClassification?> classifyAudio(String audioPath) async {
    if (!_isInitialized || _currentClassifier == null) {
      throw Exception('Model not initialized');
    }

    try {
      _isClassifying = true;
      _error = null;
      notifyListeners();

      final classification = await _currentClassifier!.classify(audioPath);
      _lastClassification = classification;
      
      return classification;
    } catch (e) {
      _error = 'Classification failed: $e';
      rethrow;
    } finally {
      _isClassifying = false;
      notifyListeners();
    }
  }

  Future<GenreClassification?> classifyAudioFromBytes(String fileName, Uint8List bytes) async {
    if (!_isInitialized || _currentClassifier == null) {
      throw Exception('Model not initialized');
    }

    try {
      _isClassifying = true;
      _error = null;
      notifyListeners();

      final classification = await _currentClassifier!.classify(fileName);
      _lastClassification = classification;
      
      return classification;
    } catch (e) {
      _error = 'Classification failed: $e';
      rethrow;
    } finally {
      _isClassifying = false;
      notifyListeners();
    }
  }

  List<String> getSupportedGenres() {
    return _currentClassifier?.getSupportedGenres() ?? [];
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  void clearLastClassification() {
    _lastClassification = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _currentClassifier?.dispose();
    super.dispose();
  }
}
