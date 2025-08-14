import '../models/genre_classification.dart';

abstract class MusicClassifier {
  Future<GenreClassification> classify(String audioPath);
  
  List<String> getSupportedGenres();
  
  String get modelName;
  
  String get modelVersion;
  
  bool get isOnlineModel;
  
  Future<void> initialize();
  
  Future<void> dispose();
}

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
