import 'music_classifier.dart';
import 'web_classifier.dart';

MusicClassifier createTensorFlowLiteClassifier() {
  return WebClassifier();
}
