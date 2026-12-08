import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:fluxer_app/core/database/daos/message_dao.dart';
import 'package:fluxer_app/features/chat/data/message_translation_source.dart';
import 'package:fluxer_app/features/chat/domain/message.dart';
import 'package:fluxer_app/features/chat/domain/message_translation.dart';
import 'package:fluxer_app/features/chat/utils/messages/message_translate_offer.dart';

class MessageTranslationService {
  MessageTranslationService({
    required this._messageDao,
    required this._sources,
  });

  static const int _maxCachedDetections = 128;

  final MessageDao _messageDao;
  final List<MessageTranslationSource> _sources;
  final LinkedHashMap<String, String?> _detections =
      LinkedHashMap<String, String?>();

  static final RegExp _protectedMessageContent = RegExp(
    r'```[\s\S]*?```|`[^`\n]*`|https?://[^\s<>]+|<[@#][!&]?\d+>|<a?:[A-Za-z0-9_]+:\d+>|@(?:everyone|here)',
  );

  Future<bool> isAvailable() async {
    return await _firstAvailable() != null;
  }

  Future<String?> detectLanguage(String text) async {
    final String sample = languageDetectionSample(text);
    if (sample.isEmpty) {
      return null;
    }
    if (_detections.containsKey(sample)) {
      return _detections[sample];
    }
    final MessageTranslationSource? source = await _firstAvailable();
    if (source == null) {
      return null;
    }
    try {
      final String? code = await source.detectLanguage(sample);
      _cacheDetection(sample, code);
      return code;
    } on Object {
      _cacheDetection(sample, null);
      return null;
    }
  }

  Future<Message> translateMessage({
    required Message message,
    required String targetLanguage,
  }) async {
    if (message.content.trim().isEmpty) {
      return message;
    }
    final List<MessageTranslationSource> sources = await _availableSources();
    if (sources.isEmpty) {
      throw const MessageTranslationUnavailableException();
    }
    final List<String> protectedParts = <String>[];
    final String translatableContent = message.content.replaceAllMapped(
      _protectedMessageContent,
      (Match match) {
        final int index = protectedParts.length;
        protectedParts.add(match.group(0)!);
        return 'ZXQFLUXERPART${index}ENDZXQ';
      },
    );
    Object? lastError;
    for (final MessageTranslationSource source in sources) {
      try {
        final TranslatedText result = await source.translate(
          text: translatableContent,
          targetLanguage: targetLanguage,
        );
        String translatedContent = result.translatedContent;
        for (int i = 0; i < protectedParts.length; i++) {
          final String placeholder = 'ZXQFLUXERPART${i}ENDZXQ';
          if (!translatedContent.contains(placeholder)) {
            throw const MessageTranslationFailedException(
              'protected text changed',
            );
          }
          translatedContent = translatedContent.replaceFirst(
            placeholder,
            protectedParts[i],
          );
        }
        final MessageTranslation translation = MessageTranslation(
          translatedContent: translatedContent,
          sourceLanguageCode: result.sourceLanguageCode,
          sourceContent: message.content,
          targetLanguageCode: result.targetLanguageCode,
        );
        // The database is only a cache. A local migration or write lock must
        // never turn a successful on-device translation into a visible failure.
        try {
          await _messageDao.saveTranslation(
            channelId: message.channelId,
            messageId: message.id,
            translation: translation,
          );
        } on Object catch (error, stackTrace) {
          debugPrint(
            'Unable to cache message translation: $error\n$stackTrace',
          );
        }
        return message.copyWith(translation: translation);
      } on MessageTranslationCancelledException {
        rethrow;
      } on Object catch (error) {
        // A device can expose both ML Kit and the Android system translator;
        // try the next local source before reporting a failure.
        lastError = error;
      }
    }
    if (lastError is MessageTranslationUnsupportedLanguageException) {
      throw lastError!;
    }
    throw MessageTranslationFailedException(lastError);
  }

  Future<Message> setShowOriginal({
    required Message message,
    required bool showOriginal,
  }) async {
    final MessageTranslation? translation = message.translation;
    if (translation == null || !translation.isValidFor(message.content)) {
      return message;
    }
    final MessageTranslation next = translation.copyWith(
      showOriginal: showOriginal,
    );
    await _messageDao.saveTranslation(
      channelId: message.channelId,
      messageId: message.id,
      translation: next,
    );
    return message.copyWith(translation: next);
  }

  void _cacheDetection(String sample, String? code) {
    _detections.remove(sample);
    _detections[sample] = code;
    while (_detections.length > _maxCachedDetections) {
      _detections.remove(_detections.keys.first);
    }
  }

  Future<MessageTranslationSource?> _firstAvailable() async {
    final List<MessageTranslationSource> sources = await _availableSources();
    return sources.isEmpty ? null : sources.first;
  }

  Future<List<MessageTranslationSource>> _availableSources() async {
    final List<MessageTranslationSource> available =
        <MessageTranslationSource>[];
    for (final MessageTranslationSource source in _sources) {
      if (await source.isAvailable()) {
        available.add(source);
      }
    }
    return available;
  }
}
