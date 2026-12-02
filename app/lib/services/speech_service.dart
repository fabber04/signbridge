import 'dart:async';
import 'dart:convert';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../models/sign_models.dart';

class SpeechInputResult {
  const SpeechInputResult({
    required this.transcript,
    required this.confidence,
    required this.needsConfirmation,
    required this.source,
  });

  final String transcript;
  final double confidence;
  final bool needsConfirmation;
  final String source;
}

class SpeechService {
  SpeechService({
    required this.backendBaseUrl,
    SpeechToText? speechToText,
    FlutterTts? tts,
  })  : _speechToText = speechToText ?? SpeechToText(),
        _tts = tts ?? FlutterTts();

  final String backendBaseUrl;
  final SpeechToText _speechToText;
  final FlutterTts _tts;

  Future<bool> initialize() async {
    return _speechToText.initialize();
  }

  Future<SpeechInputResult> transcribe({
    required UiLanguage language,
    String? uploadedAudioUrl,
  }) async {
    if (language == UiLanguage.english) {
      return _transcribeEnglishOnDevice();
    }

    if (uploadedAudioUrl == null || uploadedAudioUrl.isEmpty) {
      return const SpeechInputResult(
        transcript: '',
        confidence: 0.0,
        needsConfirmation: true,
        source: 'missing_audio_url',
      );
    }
    return _transcribeViaBackend(
      language: language,
      audioUrl: uploadedAudioUrl,
    );
  }

  Future<void> speakText({
    required String text,
    required UiLanguage language,
  }) async {
    if (text.trim().isEmpty) {
      return;
    }

    if (language == UiLanguage.english) {
      await _tts.setLanguage('en-US');
      await _tts.speak(text);
      return;
    }

    final response = await http.post(
      Uri.parse('$backendBaseUrl/tts'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(
        <String, dynamic>{
          'text': text,
          'language': language.code,
        },
      ),
    );
    if (response.statusCode >= 300) {
      throw Exception('TTS backend request failed: ${response.statusCode}');
    }
    // In production this URL should be fetched and played via an audio player.
    // For MVP wiring, we read aloud a status cue so the flow stays visible.
    await _tts.setLanguage('en-US');
    await _tts.speak('Generated ${language.label} audio on server.');
  }

  Future<SpeechInputResult> _transcribeEnglishOnDevice() async {
    final initialized = await initialize();
    if (!initialized) {
      return const SpeechInputResult(
        transcript: '',
        confidence: 0.0,
        needsConfirmation: true,
        source: 'on_device_unavailable',
      );
    }

    final completer = _EnglishSpeechCompleter();
    await _speechToText.listen(
      onResult: completer.onResult,
      listenOptions: SpeechListenOptions(
        localeId: 'en_US',
        listenMode: ListenMode.confirmation,
        partialResults: false,
      ),
    );
    final result = await completer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => const SpeechInputResult(
        transcript: '',
        confidence: 0.0,
        needsConfirmation: true,
        source: 'on_device_timeout',
      ),
    );
    await _speechToText.stop();
    return result;
  }

  Future<SpeechInputResult> _transcribeViaBackend({
    required UiLanguage language,
    required String audioUrl,
  }) async {
    final response = await http.post(
      Uri.parse('$backendBaseUrl/asr'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(
        <String, dynamic>{
          'audio_url': audioUrl,
          'language': language.code,
        },
      ),
    );
    if (response.statusCode >= 300) {
      throw Exception('ASR backend request failed: ${response.statusCode}');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return SpeechInputResult(
      transcript: (body['transcript'] ?? '').toString(),
      confidence: ((body['confidence'] ?? 0.0) as num).toDouble(),
      needsConfirmation: body['needs_confirmation'] == true,
      source: 'backend_${language.code}',
    );
  }
}

class _EnglishSpeechCompleter {
  _EnglishSpeechCompleter();

  final _completer = Completer<SpeechInputResult>();

  Future<SpeechInputResult> get future => _completer.future;

  void onResult(SpeechRecognitionResult result) {
    if (!result.finalResult) {
      return;
    }
    if (_completer.isCompleted) {
      return;
    }
    _completer.complete(
      SpeechInputResult(
        transcript: result.recognizedWords,
        confidence: result.confidence,
        needsConfirmation: result.confidence < 0.75,
        source: 'on_device_en',
      ),
    );
  }
}
