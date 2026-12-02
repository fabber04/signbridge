import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/sign_models.dart';

class CaimexStatus {
  const CaimexStatus({
    required this.configured,
    required this.demoMode,
    required this.model,
  });

  final bool configured;
  final bool demoMode;
  final String model;
}

class GlossSentenceResult {
  const GlossSentenceResult({
    required this.sentence,
    required this.language,
    required this.source,
    required this.refused,
    required this.reason,
  });

  final String sentence;
  final String language;
  final String source;
  final bool refused;
  final String reason;
}

class CaimexPhraseMatch {
  const CaimexPhraseMatch({
    required this.phraseId,
    required this.intent,
    required this.matchedText,
    required this.confidence,
    required this.needsConfirmation,
    required this.source,
    required this.refused,
    required this.reason,
  });

  final String? phraseId;
  final String? intent;
  final String? matchedText;
  final double confidence;
  final bool needsConfirmation;
  final String source;
  final bool refused;
  final String reason;

  bool get hasMatch =>
      !refused && phraseId != null && phraseId!.isNotEmpty && confidence >= 0.55;
}

class CaimexService {
  CaimexService({required this.backendBaseUrl});

  final String backendBaseUrl;

  Future<CaimexStatus> status() async {
    final response = await http.get(Uri.parse('$backendBaseUrl/caimex/status'));
    if (response.statusCode >= 300) {
      throw Exception('CAIMEX status failed: ${response.statusCode}');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return CaimexStatus(
      configured: body['configured'] == true,
      demoMode: body['demo_mode'] == true,
      model: (body['model'] ?? 'caimex/auto').toString(),
    );
  }

  Future<GlossSentenceResult> glossToSentence({
    required String glossId,
    required String glossLabel,
    required UiLanguage language,
    String displayHint = '',
  }) async {
    final response = await http.post(
      Uri.parse('$backendBaseUrl/caimex/gloss-to-sentence'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(
        <String, dynamic>{
          'gloss_id': glossId,
          'gloss_label': glossLabel,
          'language': language.code,
          'display_hint': displayHint,
        },
      ),
    );
    if (response.statusCode >= 300) {
      throw Exception('CAIMEX gloss-to-sentence failed: ${response.statusCode}');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return GlossSentenceResult(
      sentence: (body['sentence'] ?? '').toString(),
      language: (body['language'] ?? language.code).toString(),
      source: (body['source'] ?? '').toString(),
      refused: body['refused'] == true,
      reason: (body['reason'] ?? '').toString(),
    );
  }

  Future<CaimexPhraseMatch> matchPhrase({
    required String text,
    required UiLanguage language,
  }) async {
    final response = await http.post(
      Uri.parse('$backendBaseUrl/caimex/match-phrase'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(
        <String, dynamic>{
          'text': text,
          'language': language.code,
        },
      ),
    );
    if (response.statusCode >= 300) {
      throw Exception('CAIMEX match-phrase failed: ${response.statusCode}');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return CaimexPhraseMatch(
      phraseId: body['phrase_id']?.toString(),
      intent: body['intent']?.toString(),
      matchedText: body['matched_text']?.toString(),
      confidence: ((body['confidence'] ?? 0.0) as num).toDouble(),
      needsConfirmation: body['needs_confirmation'] == true,
      source: (body['source'] ?? '').toString(),
      refused: body['refused'] == true,
      reason: (body['reason'] ?? '').toString(),
    );
  }
}
