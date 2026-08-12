import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../models/genre_classification.dart';

const _healthCheckTimeout = Duration(seconds: 5);
// 60s to accommodate Cloud Run cold starts (model load only happens once per
// idle-then-request cycle, since min-instances=0 scales to zero when idle).
const _classifyTimeout = Duration(seconds: 60);

class ClassificationException implements Exception {
  final String message;
  final String? details;

  ClassificationException(this.message, [this.details]);

  @override
  String toString() {
    return details != null
        ? 'ClassificationException: $message\nDetails: $details'
        : 'ClassificationException: $message';
  }
}

/// Talks to the server/app/server.py inference server (see server/README.md).
class CloudAPIClassifier {
  final String apiEndpoint;
  final String? apiKey;

  CloudAPIClassifier({
    required this.apiEndpoint,
    this.apiKey,
  });

  String get modelName => 'Music Genre Classifier Server';

  String get modelVersion => '1.0.0';

  Future<void> initialize() async {}

  Future<void> dispose() async {}

  /// Base server URL, derived from apiEndpoint (which points at .../classify).
  String get _baseUrl => apiEndpoint.replaceAll(RegExp(r'/classify/?$'), '');

  /// Pings GET /health. Returns false on any failure (timeout, refused,
  /// unreachable, non-200) rather than throwing, since this is used for a
  /// best-effort connection status indicator.
  Future<bool> checkHealth() async {
    try {
      final response = await http
          .get(Uri.parse('$_baseUrl/health'))
          .timeout(_healthCheckTimeout);
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<GenreClassification> classify(String audioPath) {
    return _classify(
      http.MultipartFile.fromPath('audio', audioPath),
      audioPath,
    );
  }

  Future<GenreClassification> classifyBytes(String fileName, Uint8List bytes) {
    return _classify(
      Future.value(http.MultipartFile.fromBytes('audio', bytes, filename: fileName)),
      fileName,
    );
  }

  Future<GenreClassification> _classify(
    Future<http.MultipartFile> fileFuture,
    String label,
  ) async {
    try {
      final request = http.MultipartRequest('POST', Uri.parse(apiEndpoint));
      if (apiKey != null && apiKey!.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $apiKey';
      }
      request.files.add(await fileFuture);

      final response = await request.send().timeout(_classifyTimeout);
      final responseBody = await response.stream.bytesToString();

      if (response.statusCode != 200) {
        final isRedirect = response.statusCode >= 300 && response.statusCode < 400;
        throw ClassificationException(
          'Server returned ${response.statusCode}',
          isRedirect
              ? 'The server redirected the request (e.g. http -> https), which a file upload '
                  'cannot follow automatically. Check that the Server URL uses the correct '
                  'scheme (https:// for Cloud Run).'
              : responseBody,
        );
      }

      final jsonResponse = json.decode(responseBody) as Map<String, dynamic>;
      final confidences = (jsonResponse['confidences'] as Map<String, dynamic>)
          .map((key, value) => MapEntry(key, (value as num).toDouble()));
      final primaryGenre = jsonResponse['primary_genre'] as String;

      return GenreClassification(
        primaryGenre: primaryGenre,
        genreConfidences: confidences,
        timestamp: DateTime.now(),
        audioFilePath: label,
      );
    } on ClassificationException {
      rethrow;
    } on TimeoutException {
      throw ClassificationException(
        'Server did not respond within ${_classifyTimeout.inSeconds}s',
        'Check that server.py is running and reachable at $_baseUrl (see server/README.md for WSL networking setup).',
      );
    } catch (e) {
      throw ClassificationException('Failed to reach classification server', e.toString());
    }
  }
}
