enum UiLanguage {
  english(code: 'en', label: 'English'),
  shona(code: 'sn', label: 'Shona'),
  ndebele(code: 'nd', label: 'Ndebele');

  const UiLanguage({required this.code, required this.label});

  final String code;
  final String label;
}

class TopCandidate {
  const TopCandidate({
    required this.glossId,
    required this.score,
    required this.displayText,
  });

  final String glossId;
  final double score;
  final String displayText;
}

class RecognitionUiState {
  const RecognitionUiState({
    required this.candidates,
    required this.isUncertain,
  });

  final List<TopCandidate> candidates;
  final bool isUncertain;

  TopCandidate? get best => candidates.isEmpty ? null : candidates.first;
}

class PhraseEntry {
  const PhraseEntry({
    required this.id,
    required this.intent,
    required this.zslVideoAsset,
    required this.textByLanguage,
  });

  final String id;
  final String intent;
  final String zslVideoAsset;
  final Map<String, List<String>> textByLanguage;
}

class PhraseMatch {
  const PhraseMatch({
    required this.entry,
    required this.matchedText,
    required this.score,
    this.source = 'local',
  });

  final PhraseEntry entry;
  final String matchedText;
  final double score;
  final String source;
}
