import '../models/genre_classification.dart';
import 'music_classifier.dart';

class WebClassifier implements MusicClassifier {
  static const List<String> _electronicGenres = [
    'Techno',
    'House',
    'Trance',
    'Hard Techno',
    'Deep House',
    'Progressive House',
    'Tech House',
    'Minimal Techno',
    'Progressive Trance',
    'Uplifting Trance',
    'Psychedelic Trance',
    'Drum & Bass',
    'Dubstep',
    'Breakbeat',
    'Hardcore',
    'Ambient',
    'Downtempo',
    'Electro',
    'Industrial',
    'Acid House',
    'Acid Techno',
    'Hardstyle',
    'Gabber'
  ];

  @override
  String get modelName => 'Web Mock Classifier';

  @override
  String get modelVersion => '1.0.0';

  @override
  bool get isOnlineModel => false;

  @override
  List<String> getSupportedGenres() => List.unmodifiable(_electronicGenres);

  @override
  Future<void> initialize() async {
    await Future.delayed(const Duration(milliseconds: 500));
  }

  @override
  Future<void> dispose() async {
  }

  @override
  Future<GenreClassification> classify(String audioPath) async {
    await Future.delayed(const Duration(seconds: 2));
    
    final fileName = audioPath.split('/').last.toLowerCase();
    
    String predictedGenre = 'Techno';
    if (fileName.contains('house')) {
      predictedGenre = 'House';
    } else if (fileName.contains('trance')) {
      predictedGenre = 'Trance';
    } else if (fileName.contains('drum') || fileName.contains('bass')) {
      predictedGenre = 'Drum & Bass';
    } else if (fileName.contains('dubstep')) {
      predictedGenre = 'Dubstep';
    } else if (fileName.contains('ambient')) {
      predictedGenre = 'Ambient';
    }
    
    final confidences = <String, double>{};
    for (final genre in _electronicGenres) {
      if (genre == predictedGenre) {
        confidences[genre] = 0.75 + (DateTime.now().millisecond % 20) / 100.0;
      } else {
        confidences[genre] = (DateTime.now().millisecond % 25) / 100.0;
      }
    }

    return GenreClassification(
      primaryGenre: predictedGenre,
      genreConfidences: confidences,
      timestamp: DateTime.now(),
      audioFilePath: audioPath,
    );
  }
}
