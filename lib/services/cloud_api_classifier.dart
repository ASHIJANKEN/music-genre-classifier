import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/genre_classification.dart';
import 'music_classifier.dart';

class CloudAPIClassifier implements MusicClassifier {
  final String apiEndpoint;
  final String apiKey;
  
  CloudAPIClassifier({
    required this.apiEndpoint,
    required this.apiKey,
  });

  @override
  String get modelName => 'Cloud API Music Classifier';

  @override
  String get modelVersion => '2.0.0';

  @override
  bool get isOnlineModel => true;

  @override
  List<String> getSupportedGenres() => [
    'Techno',
    'House', 
    'Trance',
    'Drum & Bass',
    'Dubstep',
    'Ambient',
    'Breakbeat',
    'Hardcore',
    'Progressive House',
    'Deep House',
    'Hard Techno',
    'Minimal Techno',
  ];

  @override
  Future<void> initialize() async {
  }

  @override
  Future<void> dispose() async {
  }

  @override
  Future<GenreClassification> classify(String audioPath) async {
    try {
      final request = http.MultipartRequest('POST', Uri.parse(apiEndpoint));
      request.headers['Authorization'] = 'Bearer $apiKey';
      request.files.add(await http.MultipartFile.fromPath('audio', audioPath));
      
      final response = await request.send();
      final responseBody = await response.stream.bytesToString();
      
      if (response.statusCode != 200) {
        throw ClassificationException(
          'API request failed with status ${response.statusCode}',
          responseBody,
        );
      }
      
      final jsonResponse = json.decode(responseBody);
      final confidences = Map<String, double>.from(jsonResponse['confidences']);
      final primaryGenre = jsonResponse['primary_genre'] as String;
      
      return GenreClassification(
        primaryGenre: primaryGenre,
        genreConfidences: confidences,
        timestamp: DateTime.now(),
        audioFilePath: audioPath,
      );
    } catch (e) {
      throw ClassificationException('Cloud API classification failed', e.toString());
    }
  }
}
