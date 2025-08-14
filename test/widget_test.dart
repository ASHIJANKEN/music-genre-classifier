import 'package:flutter_test/flutter_test.dart';

import 'package:music_genre_classifier/main.dart';

void main() {
  testWidgets('Music Genre Classifier app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const MusicGenreClassifierApp());

    expect(find.text('Music Genre Classifier'), findsOneWidget);
    expect(find.text('Select Audio File'), findsOneWidget);
  });
}
