import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/cloud_api_classifier.dart';
import '../models/genre_classification.dart';

const defaultServerUrl = 'http://192.168.1.2:8000';
const _serverUrlPrefsKey = 'server_url';

class ModelProvider extends ChangeNotifier {
  CloudAPIClassifier? _classifier;
  bool _isInitialized = false;
  String _serverUrl = defaultServerUrl;
  GenreClassification? _lastClassification;
  bool _isClassifying = false;
  String? _error;

  bool get isInitialized => _isInitialized;
  String get serverUrl => _serverUrl;
  String get modelName => _classifier?.modelName ?? 'Music Genre Classifier Server';
  GenreClassification? get lastClassification => _lastClassification;
  bool get isClassifying => _isClassifying;
  String? get error => _error;

  Future<void> initializeModel() async {
    try {
      _error = null;
      notifyListeners();

      final prefs = await SharedPreferences.getInstance();
      _serverUrl = prefs.getString(_serverUrlPrefsKey) ?? defaultServerUrl;

      _classifier = CloudAPIClassifier(apiEndpoint: '$_serverUrl/classify');
      await _classifier!.initialize();

      _isInitialized = true;
      notifyListeners();
    } catch (e) {
      _error = 'Failed to initialize: $e';
      _isInitialized = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> updateServerUrl(String url) async {
    final normalized = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (normalized.isEmpty || normalized == _serverUrl) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_serverUrlPrefsKey, normalized);

    _serverUrl = normalized;
    _classifier = CloudAPIClassifier(apiEndpoint: '$_serverUrl/classify');
    notifyListeners();
  }

  Future<GenreClassification?> classifyAudio(String audioPath) async {
    if (!_isInitialized || _classifier == null) {
      throw Exception('Server not configured');
    }

    try {
      _isClassifying = true;
      _error = null;
      notifyListeners();

      final classification = await _classifier!.classify(audioPath);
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
    if (!_isInitialized || _classifier == null) {
      throw Exception('Server not configured');
    }

    try {
      _isClassifying = true;
      _error = null;
      notifyListeners();

      final classification = await _classifier!.classifyBytes(fileName, bytes);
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
    _classifier?.dispose();
    super.dispose();
  }
}
