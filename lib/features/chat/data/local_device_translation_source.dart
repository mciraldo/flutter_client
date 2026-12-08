import 'package:fluxer_app/features/chat/data/message_translation_source.dart';
import 'package:fluxer_app/features/chat/domain/message_translation.dart';
import 'package:local_translation/local_translation.dart';

/// Android's system on-device translation service (Android 12+).
///
/// This is a fallback for devices where Google ML Kit cannot download a model
/// (for example when Google Play Services is temporarily unavailable). It is
/// entirely local and never sends message text to a server.
class LocalDeviceTranslationSource implements MessageTranslationSource {
  LocalDeviceTranslationSource({LocalTranslation? plugin})
    : _plugin = plugin ?? LocalTranslation();

  final LocalTranslation _plugin;

  @override
  Future<bool> isAvailable() => _plugin.isSupported();

  @override
  Future<String?> detectLanguage(String text) async {
    try {
      final LanguageDetection detection = await _plugin.detectLanguage(text);
      final String? code = detection.languageCode?.trim();
      if (code == null || code.isEmpty || code.toLowerCase() == 'und') {
        return null;
      }
      return code.toLowerCase().split('-').first;
    } on LocalTranslationException {
      return null;
    }
  }

  @override
  Future<TranslatedText> translate({
    required String text,
    required String targetLanguage,
  }) async {
    try {
      final LanguageDetection detection = await _plugin.detectLanguage(text);
      final String? sourceLanguage = detection.languageCode
          ?.trim()
          .toLowerCase();
      if (sourceLanguage == null ||
          sourceLanguage.isEmpty ||
          sourceLanguage == 'und') {
        throw const MessageTranslationUnsupportedLanguageException();
      }
      if (sourceLanguage.split('-').first == targetLanguage.toLowerCase()) {
        throw const MessageTranslationUnsupportedLanguageException();
      }
      final TranslationResult result = await _plugin.translate(
        text,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
      );
      return TranslatedText(
        translatedContent: result.translatedText,
        sourceLanguageCode: result.sourceLanguage ?? sourceLanguage,
        targetLanguageCode: result.targetLanguage,
      );
    } on MessageTranslationUnsupportedLanguageException {
      rethrow;
    } on LocalTranslationException catch (error) {
      switch (error.code) {
        case LocalTranslationErrorCode.unsupportedPlatform:
          throw const MessageTranslationUnavailableException();
        case LocalTranslationErrorCode.unsupportedLanguagePair:
          throw const MessageTranslationUnsupportedLanguageException();
        case LocalTranslationErrorCode.cancelled:
          throw const MessageTranslationCancelledException();
        case LocalTranslationErrorCode.unknown:
          throw MessageTranslationFailedException(error);
      }
    }
  }
}
