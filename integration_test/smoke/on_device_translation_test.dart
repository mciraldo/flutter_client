import 'package:flutter_test/flutter_test.dart';
import 'package:fluxer_app/features/chat/data/google_mlkit_translation_source.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ML Kit detects English and translates to Italian', (
    WidgetTester tester,
  ) async {
    final GoogleMlKitTranslationSource source = GoogleMlKitTranslationSource();
    const String original =
        'The weather is beautiful today and I am happy to be here.';

    expect(await source.isAvailable(), isTrue);
    expect(await source.detectLanguage(original), 'en');

    final result = await source.translate(text: original, targetLanguage: 'it');
    expect(result.sourceLanguageCode, 'en');
    expect(result.targetLanguageCode, 'it');
    expect(result.translatedContent.trim(), isNotEmpty);
    expect(result.translatedContent, isNot(original));
  }, timeout: const Timeout(Duration(minutes: 8)));
}
