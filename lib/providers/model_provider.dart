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
    final normalized = _normalizeServerUrl(url.trim().replaceAll(RegExp(r'/+$'), ''));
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

  /// Cloud Run (and most hosted deployments) redirect plain HTTP to HTTPS,
  /// which the multipart POST used for classification can't reliably follow
  /// (the request body can't be replayed after a redirect), surfacing as
  /// "Server returned 302". LAN servers (server/app/server.py run locally)
  /// have no TLS, so only upgrade the scheme for non-local hosts.
  String _normalizeServerUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'http' || _isLocalHost(uri.host)) {
      return url;
    }
    return url.replaceFirst('http://', 'https://');
  }

  bool _isLocalHost(String host) {
    if (host.isEmpty || host == 'localhost' || host == '127.0.0.1') return true;
    final octets = host.split('.').map(int.tryParse).toList();
    if (octets.length == 4 && octets.every((o) => o != null)) {
      final a = octets[0]!, b = octets[1]!;
      if (a == 10) return true;
      if (a == 172 && b >= 16 && b <= 31) return true;
      if (a == 192 && b == 168) return true;
    }
    return false;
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
