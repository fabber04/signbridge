// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../models/sign_models.dart';
import '../services/caimex_service.dart';
import '../services/camera_frame_converter.dart';
import '../services/heuristic_sign_classifier.dart';
import '../services/landmark_normalizer.dart';
import '../services/mediapipe_holistic_service.dart';
import '../services/phrase_bank_service.dart';
import '../services/sign_inference_service.dart';
import '../services/speech_service.dart';
import 'avatar_preview.dart';
import 'open_landmark_tracker_stub.dart'
    if (dart.library.js_interop) 'open_landmark_tracker_web.dart';

class ConversationPage extends StatefulWidget {
  const ConversationPage({super.key});

  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  static final String _backendBaseUrl =
      kIsWeb ? 'http://127.0.0.1:8000' : 'http://10.0.2.2:8000';

  final _normalizer = const LandmarkNormalizer();
  final _frameConverter = const CameraFrameConverter();
  final _holisticService = MediapipeHolisticService();
  final _inferenceService = SignInferenceService();
  final _phraseBank = PhraseBankService();
  late final _speechService = SpeechService(backendBaseUrl: _backendBaseUrl);
  late final _caimexService = CaimexService(backendBaseUrl: _backendBaseUrl);
  final _typedController = TextEditingController();
  final _asrUrlController = TextEditingController();

  CameraController? _cameraController;
  VideoPlayerController? _videoController;

  UiLanguage _language = UiLanguage.english;
  bool _openingCamera = false;
  bool _isProcessingFrame = false;
  bool _isStreaming = false;
  bool _isListening = false;
  bool _consentAccepted = false;
  bool _caimexDemoMode = true;
  bool _caimexConfigured = false;
  bool _matchingPhrase = false;
  bool _showingSignExample = false;
  String _polishedSentence = '';
  String _activePath = 'B';

  RecognitionUiState _recognition = const RecognitionUiState(
    candidates: <TopCandidate>[],
    isUncertain: true,
  );
  final List<List<double>> _sequenceBuffer = <List<double>>[];

  String _status = 'Initializing...';
  PhraseMatch? _phraseMatch;
  int _phraseRequest = 0;
  List<PhraseMatch> _phraseSuggestions = const <PhraseMatch>[];
  Set<String> _bundledAssets = const {};

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _phraseBank.load();
      final assets = await AssetManifest.loadFromAssetBundle(rootBundle);
      _bundledAssets = assets.listAssets().toSet();
      await _inferenceService.initialize();
      unawaited(_refreshCaimexStatus());
      if (mounted) {
        setState(() => _status = 'Ready. Speak or type a reception phrase.');
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _status = 'Initialization error: $error';
      });
    }
  }

  Future<void> _refreshCaimexStatus() async {
    try {
      final status =
          await _caimexService.status().timeout(const Duration(seconds: 4));
      if (!mounted) {
        return;
      }
      setState(() {
        _caimexConfigured = status.configured;
        _caimexDemoMode = status.demoMode;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _caimexConfigured = false;
        _caimexDemoMode = true;
      });
    }
  }

  @override
  void dispose() {
    _typedController.dispose();
    _asrUrlController.dispose();
    _cameraController?.dispose();
    _videoController?.dispose();
    _holisticService.dispose();
    unawaited(_inferenceService.dispose());
    super.dispose();
  }

  Future<void> _startLiveRecognition() async {
    if (!_consentAccepted ||
        !_inferenceService.usingOnnx ||
        _openingCamera ||
        _isStreaming) {
      return;
    }
    setState(() => _openingCamera = true);
    CameraController? pendingCamera;
    try {
      await _holisticService.initialize();
      if (!mounted || _activePath != 'A') {
        return;
      }
      final cameras = await availableCameras();
      if (!mounted || _activePath != 'A') {
        return;
      }
      if (cameras.isEmpty) {
        throw StateError('No camera found');
      }
      final front = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final camera = pendingCamera = CameraController(
        front,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await camera.initialize();
      if (!mounted || _activePath != 'A') {
        return;
      }
      _sequenceBuffer.clear();
      await camera.startImageStream((CameraImage image) {
        unawaited(_handleCameraFrame(image));
      });
      if (!mounted || _activePath != 'A') {
        return;
      }
      setState(() {
        _cameraController = camera;
        pendingCamera = null;
        _isStreaming = true;
        _status = 'Path A live: sign toward the camera...';
      });
    } catch (error) {
      if (mounted && _activePath == 'A') {
        setState(() => _status = 'Unable to start live recognition: $error');
      }
    } finally {
      try {
        await pendingCamera?.dispose();
      } finally {
        if (mounted) {
          setState(() => _openingCamera = false);
        }
      }
    }
  }

  Future<void> _stopLiveRecognition() async {
    final camera = _cameraController;
    if (camera == null) {
      return;
    }
    setState(() {
      _cameraController = null;
      _isStreaming = false;
      _status = 'Camera stopped.';
    });
    await camera.dispose();
  }

  Future<void> _handleCameraFrame(CameraImage image) async {
    final camera = _cameraController;
    if (!_isStreaming || _isProcessingFrame || !mounted) {
      return;
    }
    _isProcessingFrame = true;
    try {
      final visionImage = _frameConverter.toVisionImage(image);
      if (visionImage == null) {
        return;
      }
      final frame = await _holisticService.detect(visionImage);
      if (!mounted || !_isStreaming || camera != _cameraController) {
        return;
      }
      if (frame == null) {
        if (mounted) {
          setState(() {
            _status = 'Path A tracking... keep a hand visible.';
          });
        }
        return;
      }

      final normalized = _normalizer.normalizeFrame(
        leftHand: frame.leftHand,
        rightHand: frame.rightHand,
        pose: frame.pose,
        faceBlendshapes: frame.faceBlendshapes,
      );
      _sequenceBuffer.add(normalized);
      while (_sequenceBuffer.length > 30) {
        _sequenceBuffer.removeAt(0);
      }

      if (_sequenceBuffer.length < 12) {
        if (mounted) {
          setState(() {
            _status =
                'Path A collecting motion ${_sequenceBuffer.length}/12...';
          });
        }
        return;
      }

      final sequence = _normalizer.withVelocity(
        _normalizer.padOrTrim(_sequenceBuffer),
      );
      final recognition = await _inferenceService.inferTopCandidates(
        sequence,
        language: _language,
      );

      if (!mounted || !_isStreaming || camera != _cameraController) {
        return;
      }
      setState(() {
        _recognition = recognition;
        _showingSignExample = false;
        _polishedSentence = '';
        _status = recognition.best == null
            ? 'Path A: no recognition yet.'
            : recognition.isUncertain
                ? 'Path A uncertain. Keep signing or tap Simulate.'
                : 'Path A recognized ${(recognition.best!.score * 100).toStringAsFixed(0)}% · ${recognition.best!.displayText}';
      });
    } catch (error) {
      if (mounted && _isStreaming && camera == _cameraController) {
        setState(() {
          _status = 'Path A error: $error';
        });
      }
    } finally {
      _isProcessingFrame = false;
    }
  }

  void _simulatePathA(String glossId) {
    final recognition = _inferenceService.simulateGloss(
      glossId,
      language: _language,
    );
    setState(() {
      _recognition = recognition;
      _showingSignExample = true;
      _polishedSentence = '';
      _activePath = 'A';
      _status = 'Path A simulate: ${recognition.best?.displayText ?? glossId}';
    });
  }

  Future<void> _polishAndSpeakBestCandidate() async {
    final best = _recognition.best;
    if (best == null) {
      return;
    }
    setState(
        () => _status = 'CAIMEX polishing gloss into ${_language.label}...');
    try {
      final polished = await _caimexService.glossToSentence(
        glossId: best.glossId,
        glossLabel: best.glossId,
        language: _language,
        displayHint: best.displayText,
      );
      if (!mounted) {
        return;
      }
      final sentence = polished.sentence.trim().isEmpty
          ? best.displayText
          : polished.sentence;
      setState(() {
        _polishedSentence = sentence;
        _status = polished.refused
            ? 'CAIMEX refused polish (${polished.reason}). Speaking fallback.'
            : 'Path A → text via ${polished.source}: $sentence';
      });
      await _speechService.speakText(text: sentence, language: _language);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _polishedSentence = best.displayText;
        _status = 'CAIMEX unavailable ($error). Speaking recognition text.';
      });
      await _speechService.speakText(
        text: best.displayText,
        language: _language,
      );
    }
  }

  Future<void> _listenSpeech() async {
    setState(() {
      _isListening = true;
      _activePath = 'B';
      _status = 'Path B listening...';
    });
    try {
      final result = await _speechService.transcribe(
        language: _language,
        uploadedAudioUrl: _asrUrlController.text.trim(),
      );
      if (!mounted) {
        return;
      }
      if (result.transcript.trim().isEmpty) {
        setState(
            () => _status = 'No speech captured. Try again or type a message.');
        return;
      }
      final transcript = await _confirmTranscript(result.transcript);
      if (!mounted) {
        return;
      }
      if (transcript.isEmpty) {
        setState(() => _status = 'Transcript discarded.');
        return;
      }
      setState(() {
        _typedController.text = transcript;
        _status = 'Speech captured from ${result.source}';
      });
      await _matchTypedResponse();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _status = 'Speech input failed: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isListening = false;
        });
      }
    }
  }

  Future<String> _confirmTranscript(String initial) async {
    var transcript = initial;
    final confirmed = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Confirm transcript'),
          content: TextFormField(
            initialValue: initial,
            onChanged: (value) => transcript = value,
            decoration: const InputDecoration(
              labelText: 'Edit transcript if needed',
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: const Text('Discard'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, transcript.trim()),
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    );
    return confirmed ?? '';
  }

  Future<void> _runPathBExample(String text) async {
    _typedController.text = text;
    await _matchTypedResponse();
  }

  void _clearPhraseResult() {
    final previous = _videoController;
    setState(() {
      _phraseRequest++;
      _videoController = null;
      _phraseMatch = null;
      _phraseSuggestions = const [];
      _matchingPhrase = false;
      _status = 'Speak or type a reception phrase.';
    });
    if (previous != null) {
      unawaited(previous.dispose());
    }
  }

  Future<void> _matchTypedResponse() async {
    _clearPhraseResult();
    final request = _phraseRequest;
    final text = _typedController.text.trim();
    final language = _language;
    if (text.isEmpty) {
      return;
    }

    final local = _phraseBank.matchText(text: text, language: language);
    var match = local?.score == 1 ? local : null;
    final suggestions = _phraseBank.suggestMatches(
      text: text,
      language: language,
      limit: 3,
    );

    if (match == null) {
      setState(() {
        _matchingPhrase = true;
        _status = 'Checking supported reception phrases…';
      });
      try {
        final result = await _caimexService
            .matchPhrase(
              text: text,
              language: language,
            )
            .timeout(const Duration(seconds: 6));
        if (!mounted || request != _phraseRequest) {
          return;
        }
        if (result.refused) {
          setState(() {
            _matchingPhrase = false;
            _status =
                'This message could not be matched. Try a supported reception phrase.';
          });
          return;
        }
        final entry = result.hasMatch && result.phraseId != null
            ? _phraseBank.entryById(result.phraseId!)
            : null;
        final options = entry?.textByLanguage[language.code];
        if (entry != null && options != null && options.isNotEmpty) {
          final candidate = PhraseMatch(
            entry: entry,
            matchedText: options.first,
            score: result.confidence,
            source: result.source,
          );
          if (result.needsConfirmation) {
            setState(() {
              _matchingPhrase = false;
              _phraseSuggestions = [candidate];
              _status = 'Confirm the suggested phrase before continuing.';
            });
            return;
          }
          match = candidate;
        }
      } catch (_) {
        // The local phrase suggestions remain available when CAIMEX is offline.
      }
    }

    if (!mounted || request != _phraseRequest) {
      return;
    }
    final resolved = match;
    setState(() {
      _matchingPhrase = false;
      _phraseMatch = resolved;
      _phraseSuggestions = resolved == null ? suggestions : const [];
      _status = resolved == null
          ? 'No reliable match. Choose a supported phrase or try again.'
          : 'Phrase matched.';
    });

    if (resolved == null) {
      return;
    }
    if (!_bundledAssets.contains(resolved.entry.zslVideoAsset)) {
      setState(() => _status = 'Phrase matched. Avatar preview available.');
      return;
    }

    final controller =
        VideoPlayerController.asset(resolved.entry.zslVideoAsset);
    try {
      await controller.initialize();
      if (!mounted || request != _phraseRequest) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.play();
      if (!mounted || request != _phraseRequest) {
        await controller.dispose();
        return;
      }
      setState(() {
        _videoController = controller;
        _status = 'Phrase video ready.';
      });
    } catch (_) {
      await controller.dispose();
      if (!mounted || request != _phraseRequest) {
        return;
      }
      setState(() =>
          _status = 'Reviewed video unavailable. Avatar preview is available.');
    }
  }

  Future<void> _applySuggestion(PhraseMatch suggestion) async {
    if (!mounted) {
      return;
    }
    _typedController.text = suggestion.matchedText;
    await _matchTypedResponse();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _cameraController;
    final video = _videoController;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('SignBridge'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Text(
                _caimexConfigured && !_caimexDemoMode
                    ? 'CAIMEX live'
                    : 'Local phrases',
                style: theme.textTheme.labelMedium,
              ),
            ),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              _SafetyBanner(
                consentAccepted: _consentAccepted,
                onAccept: () => setState(() => _consentAccepted = true),
              ),
              if (_consentAccepted) ...<Widget>[
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const <ButtonSegment<String>>[
                    ButtonSegment<String>(
                      value: 'A',
                      label: Text('Sign to text'),
                      icon: Icon(Icons.front_hand),
                    ),
                    ButtonSegment<String>(
                      value: 'B',
                      label: Text('Speech or text'),
                      icon: Icon(Icons.closed_caption),
                    ),
                  ],
                  selected: <String>{_activePath},
                  onSelectionChanged: (value) {
                    if (value.first == 'B') {
                      unawaited(_stopLiveRecognition());
                    }
                    setState(() => _activePath = value.first);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<UiLanguage>(
                  initialValue: _language,
                  items: UiLanguage.values
                      .map(
                        (lang) => DropdownMenuItem<UiLanguage>(
                          value: lang,
                          child: Text(lang.label),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value == null) {
                      return;
                    }
                    setState(() => _language = value);
                    _clearPhraseResult();
                  },
                  decoration: const InputDecoration(
                    labelText: 'Conversation language',
                  ),
                ),
                const SizedBox(height: 16),
                if (_activePath == 'A') ..._buildPathA(camera, theme),
                if (_activePath == 'B') ..._buildPathB(video, theme),
              ],
              const SizedBox(height: 16),
              Semantics(
                  liveRegion: true,
                  child: Text(_status, style: theme.textTheme.bodySmall)),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPathA(CameraController? camera, ThemeData theme) {
    return <Widget>[
      Text('Deaf → hearing', style: theme.textTheme.titleMedium),
      const SizedBox(height: 4),
      Text(
        'Use the camera for supported reception signs, or select an example to explore the response.',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      if (camera != null) ...<Widget>[
        AspectRatio(
          aspectRatio: camera.value.aspectRatio,
          child: CameraPreview(camera),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            FilledButton.icon(
              onPressed:
                  _isStreaming ? _stopLiveRecognition : _startLiveRecognition,
              icon: Icon(
                  _isStreaming ? Icons.stop_circle : Icons.play_circle_fill),
              label: Text(_isStreaming ? 'Stop live' : 'Start live'),
            ),
            OutlinedButton.icon(
              onPressed: _sequenceBuffer.isEmpty
                  ? null
                  : () {
                      setState(() {
                        _sequenceBuffer.clear();
                        _recognition = const RecognitionUiState(
                          candidates: <TopCandidate>[],
                          isUncertain: true,
                        );
                        _polishedSentence = '';
                        _status = 'Sequence cleared.';
                      });
                    },
              icon: const Icon(Icons.refresh),
              label: const Text('Reset'),
            ),
          ],
        ),
      ] else if (kIsWeb) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: openLandmarkTracker,
            icon: const Icon(Icons.videocam_outlined),
            label: const Text('Open hand and pose tracker'),
          ),
        ),
        const Text('The tracker shows landmarks. Identifying ZSL phrases requires a trained model.'),
      ] else if (_inferenceService.usingOnnx)
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _openingCamera ? null : _startLiveRecognition,
            icon: const Icon(Icons.videocam_outlined),
            label: Text(_openingCamera ? 'Opening camera…' : 'Start camera'),
          ),
        )
      else
        const Text(
            'Live recognition requires a trained ONNX model on a supported device.'),
      const SizedBox(height: 12),
      Text('Sign examples', style: theme.textTheme.labelLarge),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: HeuristicSignClassifier.glossIds.map((glossId) {
          return ActionChip(
            label: Text(
              HeuristicSignClassifier.displayTextForGloss(glossId, _language),
            ),
            onPressed: () => _simulatePathA(glossId),
          );
        }).toList(),
      ),
      const SizedBox(height: 12),
      _RecognitionCard(
        recognition: _recognition,
        polishedSentence: _polishedSentence,
        showingExample: _showingSignExample,
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: _recognition.isUncertain || _recognition.best == null
            ? null
            : _polishAndSpeakBestCandidate,
        icon: const Icon(Icons.volume_up),
        label: const Text('Speak via CAIMEX'),
      ),
    ];
  }

  List<Widget> _buildPathB(VideoPlayerController? video, ThemeData theme) {
    return <Widget>[
      Text('Hearing → Deaf', style: theme.textTheme.titleMedium),
      const SizedBox(height: 4),
      Text(
        'Speak or type a reception phrase to find the corresponding response.',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      Text('Supported reception phrases', style: theme.textTheme.labelLarge),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final phrase in _phraseBank.allEntries())
            if (phrase.textByLanguage[_language.code] case [final label, ...])
              ActionChip(
                label: Text(label),
                onPressed: () => _runPathBExample(label),
              ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _typedController,
        onChanged: (_) => _clearPhraseResult(),
        maxLines: 2,
        decoration: const InputDecoration(
          labelText: 'Hearing user message',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 8),
      if (_language != UiLanguage.english)
        TextField(
          controller: _asrUrlController,
          decoration: const InputDecoration(
            labelText: 'ASR audio URL (Shona/Ndebele backend path)',
            border: OutlineInputBorder(),
          ),
        ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          FilledButton.icon(
            onPressed: _isListening ? null : _listenSpeech,
            icon: const Icon(Icons.mic),
            label: Text(_isListening ? 'Listening...' : 'Speak a phrase'),
          ),
          OutlinedButton.icon(
            onPressed: _matchingPhrase ? null : _matchTypedResponse,
            icon: const Icon(Icons.play_circle),
            label: Text(_matchingPhrase ? 'Finding phrase…' : 'Find phrase'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (_phraseMatch case final match?) ...<Widget>[
        if (video != null && video.value.isInitialized)
          AspectRatio(
            aspectRatio: video.value.aspectRatio,
            child: VideoPlayer(video),
          )
        else
          AvatarPreview(
            key: ValueKey('avatar-$_phraseRequest'),
            intent: match.entry.intent,
            phrase: match.matchedText,
            autoPlay: false,
          ),
      ],
      if (_phraseMatch == null && _phraseSuggestions.isNotEmpty) ...<Widget>[
        const SizedBox(height: 8),
        const Text('Closest supported phrases'),
        const SizedBox(height: 6),
        ..._phraseSuggestions.map(
          (suggestion) => Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _applySuggestion(suggestion),
              icon: const Icon(Icons.short_text),
              label: Text(
                '${suggestion.matchedText} (${(suggestion.score * 100).toStringAsFixed(0)}%)',
              ),
            ),
          ),
        ),
      ],
    ];
  }
}

class _SafetyBanner extends StatelessWidget {
  const _SafetyBanner({
    required this.consentAccepted,
    required this.onAccept,
  });

  final bool consentAccepted;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFE8F1F8),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Safety & consent',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            const Text(
              'SignBridge assists reception-desk communication only. '
              'Camera frames stay on-device for landmark extraction. '
              'Transcripts and gloss text may be sent to CAIMEX for phrasing. '
              'Do not enter medical, legal, or confidential details. '
              'Always confirm uncertain results before acting.',
            ),
            if (!consentAccepted) ...<Widget>[
              const SizedBox(height: 10),
              FilledButton(
                onPressed: onAccept,
                child: const Text('I understand — continue'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RecognitionCard extends StatelessWidget {
  const _RecognitionCard({
    required this.recognition,
    required this.polishedSentence,
    required this.showingExample,
  });

  final RecognitionUiState recognition;
  final String polishedSentence;
  final bool showingExample;

  @override
  Widget build(BuildContext context) {
    final top3 = recognition.candidates;
    final best = recognition.best;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              best == null
                  ? 'No sign recognized yet'
                  : showingExample
                      ? 'Selected example: ${best.displayText}'
                      : 'Top result: ${best.displayText} (${(best.score * 100).toStringAsFixed(1)}%)',
            ),
            const SizedBox(height: 4),
            if (showingExample) const Text('Example selected manually.'),
            if (polishedSentence.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text('CAIMEX sentence: $polishedSentence'),
            ],
            const SizedBox(height: 8),
            if (best != null && recognition.isUncertain)
              const Text(
                'Model uncertain: show top-3 and ask for repeat or typed fallback.',
                style: TextStyle(color: Colors.deepOrange),
              ),
            if (top3.isNotEmpty) const SizedBox(height: 8),
            if (!showingExample)
              ...top3.map(
                (candidate) => Text(
                  '${candidate.displayText} — ${(candidate.score * 100).toStringAsFixed(1)}%',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
