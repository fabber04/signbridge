import 'dart:math';

import 'package:flutter/services.dart';
import 'package:yaml/yaml.dart';

import '../models/sign_models.dart';

class PhraseBankService {
  static const String _assetPath = 'assets/data/phrases.yaml';

  List<PhraseEntry> _entries = const <PhraseEntry>[];
  double _threshold = 0.72;

  Future<void> load() async {
    final raw = await rootBundle.loadString(_assetPath);
    final doc = loadYaml(raw) as YamlMap;
    final threshold = doc['default_match_threshold'];
    if (threshold is num) {
      _threshold = threshold.toDouble();
    }

    final phraseRows =
        (doc['phrases'] as YamlList?)?.toList() ?? const <dynamic>[];
    _entries = phraseRows.map((dynamic row) {
      final map = row as YamlMap;
      final text = <String, List<String>>{};
      final textByLang = map['text'] as YamlMap;
      for (final key in textByLang.keys) {
        final list = (textByLang[key] as YamlList)
            .map((dynamic it) => it.toString().toLowerCase())
            .toList();
        text[key.toString()] = list;
      }
      return PhraseEntry(
        id: map['id'].toString(),
        intent: map['intent'].toString(),
        zslVideoAsset: map['zsl_video_asset'].toString(),
        textByLanguage: text,
      );
    }).toList();
  }

  PhraseMatch? matchText({
    required String text,
    required UiLanguage language,
  }) {
    final candidates = suggestMatches(text: text, language: language, limit: 1);
    if (candidates.isEmpty || candidates.first.score < _threshold) {
      return null;
    }
    return candidates.first;
  }

  List<PhraseEntry> allEntries() => _entries;

  PhraseEntry? entryById(String id) {
    for (final entry in _entries) {
      if (entry.id == id) {
        return entry;
      }
    }
    return null;
  }

  List<PhraseMatch> suggestMatches({
    required String text,
    required UiLanguage language,
    int limit = 3,
  }) {
    if (_entries.isEmpty) {
      return const <PhraseMatch>[];
    }
    final normalized = _normalize(text);
    if (normalized.isEmpty) {
      return const <PhraseMatch>[];
    }

    final matches = <PhraseMatch>[];
    for (final entry in _entries) {
      final options = entry.textByLanguage[language.code] ?? const <String>[];
      for (final option in options) {
        matches.add(
          PhraseMatch(
            entry: entry,
            matchedText: option,
            score: _similarity(normalized, option),
          ),
        );
      }
    }
    matches.sort((a, b) => b.score.compareTo(a.score));
    final top = <PhraseMatch>[];
    final seen = <String>{};
    for (final match in matches) {
      if (seen.add(match.entry.id)) {
        top.add(match);
      }
      if (top.length >= limit) {
        break;
      }
    }
    return top;
  }

  String _normalize(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp(r'[.!?…]+$'), '')
        .trimRight()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  double _similarity(String source, String target) {
    if (source == target) {
      return 1.0;
    }
    final distance = _levenshtein(source, target);
    final maxLen = max(source.length, target.length);
    if (maxLen == 0) {
      return 1.0;
    }
    return 1 - (distance / maxLen);
  }

  int _levenshtein(String s, String t) {
    final rows = s.length + 1;
    final cols = t.length + 1;
    final matrix = List<List<int>>.generate(
      rows,
      (_) => List<int>.filled(cols, 0),
    );
    for (var i = 0; i < rows; i++) {
      matrix[i][0] = i;
    }
    for (var j = 0; j < cols; j++) {
      matrix[0][j] = j;
    }
    for (var i = 1; i < rows; i++) {
      for (var j = 1; j < cols; j++) {
        final cost = s[i - 1] == t[j - 1] ? 0 : 1;
        matrix[i][j] = min(
          min(
            matrix[i - 1][j] + 1,
            matrix[i][j - 1] + 1,
          ),
          matrix[i - 1][j - 1] + cost,
        );
      }
    }
    return matrix[s.length][t.length];
  }
}
