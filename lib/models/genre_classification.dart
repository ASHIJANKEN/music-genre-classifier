class GenreClassification {
  final String primaryGenre;
  final Map<String, double> genreConfidences;
  final DateTime timestamp;
  final String audioFilePath;

  GenreClassification({
    required this.primaryGenre,
    required this.genreConfidences,
    required this.timestamp,
    required this.audioFilePath,
  });

  double get primaryConfidence => genreConfidences[primaryGenre] ?? 0.0;

  List<MapEntry<String, double>> get sortedGenres {
    var entries = genreConfidences.entries.toList();
    entries.sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  Map<String, dynamic> toJson() {
    return {
      'primaryGenre': primaryGenre,
      'genreConfidences': genreConfidences,
      'timestamp': timestamp.toIso8601String(),
      'audioFilePath': audioFilePath,
    };
  }

  factory GenreClassification.fromJson(Map<String, dynamic> json) {
    return GenreClassification(
      primaryGenre: json['primaryGenre'],
      genreConfidences: Map<String, double>.from(json['genreConfidences']),
      timestamp: DateTime.parse(json['timestamp']),
      audioFilePath: json['audioFilePath'],
    );
  }
}
