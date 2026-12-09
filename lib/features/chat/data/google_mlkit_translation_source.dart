import 'package:flutter/foundation.dart';
import 'package:fluxer_app/features/chat/data/message_translation_source.dart';
import 'package:fluxer_app/features/chat/domain/message_translation.dart';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

/// Google ML Kit's on-device translation bridge.
///
/// ML Kit downloads the language models on the first translation and then
/// performs detection and translation locally. No API key or server request
/// is used by this source.
class GoogleMlKitTranslationSource implements MessageTranslationSource {
  final OnDeviceTranslatorModelManager _modelManager =
      OnDeviceTranslatorModelManager();

  static const Map<String, TranslateLanguage> _languages =
      <String, TranslateLanguage>{
        'af': TranslateLanguage.afrikaans,
        'ar': TranslateLanguage.arabic,
        'bg': TranslateLanguage.bulgarian,
        'ca': TranslateLanguage.catalan,
        'cs': TranslateLanguage.czech,
        'da': TranslateLanguage.danish,
        'de': TranslateLanguage.german,
        'el': TranslateLanguage.greek,
        'en': TranslateLanguage.english,
        'es': TranslateLanguage.spanish,
        'fa': TranslateLanguage.persian,
        'fi': TranslateLanguage.finnish,
        'fr': TranslateLanguage.french,
        'he': TranslateLanguage.hebrew,
        'hi': TranslateLanguage.hindi,
        'hu': TranslateLanguage.hungarian,
        'id': TranslateLanguage.indonesian,
        'it': TranslateLanguage.italian,
        'ja': TranslateLanguage.japanese,
        'ko': TranslateLanguage.korean,
        'lt': TranslateLanguage.lithuanian,
        'lv': TranslateLanguage.latvian,
        'nl': TranslateLanguage.dutch,
        'no': TranslateLanguage.norwegian,
        'pl': TranslateLanguage.polish,
        'pt': TranslateLanguage.portuguese,
        'ro': TranslateLanguage.romanian,
        'ru': TranslateLanguage.russian,
        'sk': TranslateLanguage.slovak,
        'sl': TranslateLanguage.slovenian,
        'sv': TranslateLanguage.swedish,
        'th': TranslateLanguage.thai,
        'tr': TranslateLanguage.turkish,
        'uk': TranslateLanguage.ukrainian,
        'vi': TranslateLanguage.vietnamese,
        'zh': TranslateLanguage.chinese,
      };

  @override
  Future<bool> isAvailable() async {
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  @override
  Future<String?> detectLanguage(String text) async {
    final LanguageIdentifier identifier = LanguageIdentifier(
      confidenceThreshold: 0.5,
    );
    try {
      final String code = await identifier.identifyLanguage(text);
      if (code.trim().isEmpty || code.toLowerCase() == 'und') {
        return null;
      }
      return code.toLowerCase().split('-').first;
    } finally {
      await identifier.close();
    }
  }

  @override
  Future<TranslatedText> translate({
    required String text,
    required String targetLanguage,
  }) async {
    final String? sourceCode = await detectLanguage(text);
    final TranslateLanguage? source = _languages[sourceCode];
    final TranslateLanguage? target = _languages[targetLanguage.toLowerCase()];
    if (source == null || target == null || source == target) {
      throw const MessageTranslationUnsupportedLanguageException();
    }

    // Prime the models when the manager is available. This makes the first
    // translation reliable on emulators and devices with a fresh Play
    // Services install. It is deliberately best effort: the translator's
    // own downloadModelIfNeeded() remains the authoritative fallback.
    await _tryEnsureModel(source);
    await _tryEnsureModel(target);

    Object? lastError;
    for (int attempt = 0; attempt < 2; attempt++) {
      final OnDeviceTranslator translator = OnDeviceTranslator(
        sourceLanguage: source,
        targetLanguage: target,
      );
      try {
        final String translated = await translator.translateText(text);
        return TranslatedText(
          translatedContent: translated,
          sourceLanguageCode: sourceCode ?? '',
          targetLanguageCode: targetLanguage,
        );
      } on Object catch (error) {
        lastError = error;
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      } finally {
        await translator.close();
      }
    }
    throw MessageTranslationFailedException(lastError);
  }

  Future<void> _tryEnsureModel(TranslateLanguage language) async {
    final String code = language.bcpCode;
    try {
      if (await _modelManager.isModelDownloaded(code)) {
        return;
      }
      await _modelManager.downloadModel(code, isWifiRequired: false);
    } on Object catch (error, stackTrace) {
      // A transient model-manager error must not prevent ML Kit's built-in
      // download path from attempting the translation.
      debugPrint('Unable to prefetch ML Kit model $code: $error\n$stackTrace');
    }
  }
}
