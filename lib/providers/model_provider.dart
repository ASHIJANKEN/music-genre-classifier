import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/cloud_api_classifier.dart';
import '../models/genre_classification.dart';

const defaultServerUrl = 'http://192.168.1.2:8000';
const _serverUrlPrefsKey = 'server_url';
const _apiKeyPrefsKey = 'api_key';
const _healthCheckInterval = Duration(seconds: 15);

enum ConnectionStatus { unknown, checking, connected, disconnected }

class ModelProvider extends ChangeNotifier {
  CloudAPIClassifier? _classifier;
  bool _isInitialized = false;
  String _serverUrl = defaultServerUrl;
  String _apiKey = '';
  GenreClassification? _lastClassification;
  bool _isClassifying = false;
  String? _error;
  ConnectionStatus _connectionStatus = ConnectionStatus.unknown;
  Timer? _healthCheckTimer;

  bool get isInitialized => _isInitialized;
  String get serverUrl => _serverUrl;
  String get apiKey => _apiKey;
  String get modelName => _classifier?.modelName ?? 'Music Genre Classifier Server';
  GenreClassification? get lastClassification => _lastClassification;
  bool get isClassifying => _isClassifying;
  String? get error => _error;
  ConnectionStatus get connectionStatus => _connectionStatus;

  Future<void> initializeModel() async {
    try {
      _error = null;
      notifyListeners();

      final prefs = await SharedPreferences.getInstance();
      _serverUrl = prefs.getString(_serverUrlPrefsKey) ?? defaultServerUrl;
      _apiKey = prefs.getString(_apiKeyPrefsKey) ?? '';

      _classifier = CloudAPIClassifier(apiEndpoint: '$_serverUrl/classify', apiKey: _apiKey);
      await _classifier!.initialize();

      _isInitialized = true;
      notifyListeners();

      _startHealthChecks();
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
    _classifier = CloudAPIClassifier(apiEndpoint: '$_serverUrl/classify', apiKey: _apiKey);
    _connectionStatus = ConnectionStatus.unknown;
    notifyListeners();

    await checkConnection();
  }

  Future<void> updateApiKey(String key) async {
    final normalized = key.trim();
    if (normalized == _apiKey) return;

    final prefs = await SharedPreferences.getInstance();
    if (normalized.isEmpty) {
      await prefs.remove(_apiKeyPrefsKey);
    } else {
      await prefs.setString(_apiKeyPrefsKey, normalized);
    }

    _apiKey = normalized;
    _classifier = CloudAPIClassifier(apiEndpoint: '$_serverUrl/classify', apiKey: _apiKey);
    _connectionStatus = ConnectionStatus.unknown;
    notifyListeners();

    await checkConnection();
  }

  void _startHealthChecks() {
    _healthCheckTimer?.cancel();
    unawaited(checkConnection());
    _healthCheckTimer = Timer.periodic(_healthCheckInterval, (_) => checkConnection());
  }

  Future<void> checkConnection() async {
    final classifier = _classifier;
    if (classifier == null) return;

    _connectionStatus = ConnectionStatus.checking;
    notifyListeners();

    final isHealthy = await classifier.checkHealth();

    // The classifier (and thus the endpoint being checked) may have changed
    // while the health request was in flight, e.g. the user edited the
    // server URL mid-check — discard the stale result in that case.
    if (!identical(classifier, _classifier)) return;

    _connectionStatus = isHealthy ? ConnectionStatus.connected : ConnectionStatus.disconnected;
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
    _healthCheckTimer?.cancel();
    _classifier?.dispose();
    super.dispose();
  }
}
