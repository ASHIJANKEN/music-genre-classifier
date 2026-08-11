import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../models/genre_classification.dart';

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

/// Talks to the ml/server.py inference server (see ml/README.md).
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

      final response = await request.send();
      final responseBody = await response.stream.bytesToString();

      if (response.statusCode != 200) {
        throw ClassificationException(
          'Server returned ${response.statusCode}',
          responseBody,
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
    } catch (e) {
      throw ClassificationException('Failed to reach classification server', e.toString());
    }
  }
}
