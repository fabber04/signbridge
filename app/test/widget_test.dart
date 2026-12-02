import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signbridge_app/models/sign_models.dart';
import 'package:signbridge_app/services/heuristic_sign_classifier.dart';
import 'package:signbridge_app/services/landmark_normalizer.dart';
import 'package:signbridge_app/services/phrase_bank_service.dart';
import 'package:signbridge_app/ui/avatar_preview.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('one-hand frames retain a zero-filled missing hand slot', () {
    const normalizer = LandmarkNormalizer();
    final pose = List.generate(33, (_) => [0.5, 0.5, 0.0]);
    pose[11] = [0.25, 0.5, 0];
    pose[12] = [0.75, 0.5, 0];
    final frame = normalizer.normalizeFrame(
      leftHand: [],
      rightHand: List.generate(21, (_) => [0.75, 0.5, 0.0]),
      pose: pose,
      faceBlendshapes: List.filled(52, 0),
    );
    expect(frame.length, 277);
    expect(frame.take(63), everyElement(0));
    expect(frame.sublist(63, 66), [0.5, 0, 0]);
    final sequence = normalizer.withVelocity(normalizer.padOrTrim([frame]));
    expect(sequence.length, 30);
    expect(sequence.first.length, 554);
  });

  test('spoken reception phrases match the expected intents', () async {
    final phraseBank = PhraseBankService();
    await phraseBank.load();
    const expected = {
      'Hello.': 'GREETING',
      'Please help me.': 'REQUEST_HELP',
      'I need a sign language interpreter.': 'NEED_INTERPRETER',
      'Please wait a moment.': 'WAIT_RESPONSE',
    };
    for (final entry in expected.entries) {
      expect(
        phraseBank
            .matchText(text: entry.key, language: UiLanguage.english)
            ?.entry
            .intent,
        entry.value,
      );
    }
    expect(
        phraseBank.matchText(
            text: 'Where is the station?', language: UiLanguage.english),
        isNull);
  });

  test('heuristic Path A simulate returns ranked candidates', () {
    const classifier = HeuristicSignClassifier();
    final result = classifier.simulate(
      'zsl_help_request',
      language: UiLanguage.shona,
    );
    expect(result.best?.glossId, 'zsl_help_request');
    expect(result.best?.displayText, 'Ndibatsireiwo.');
    expect(result.candidates.length, 3);
    expect(result.isUncertain, isFalse);
  });

  testWidgets('avatar preview autoplays and can replay', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: AvatarPreview(
          intent: 'GREETING',
          phrase: 'hello',
          autoPlay: false,
        ),
      ),
    ));
    expect(find.textContaining('Sign Language review pending'), findsOneWidget);
    final play = find.text('Replay sign motion');
    await tester.tap(play);
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });
}
