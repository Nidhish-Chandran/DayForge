/// Optional mood tags for personal diary entries.
enum DiaryMood {
  happy('happy', 'Happy', '😊'),
  calm('calm', 'Calm', '😌'),
  grateful('grateful', 'Grateful', '🙏'),
  neutral('neutral', 'Neutral', '😐'),
  tired('tired', 'Tired', '😴'),
  anxious('anxious', 'Anxious', '😰'),
  sad('sad', 'Sad', '😔'),
  frustrated('frustrated', 'Frustrated', '😤');

  const DiaryMood(this.storageValue, this.label, this.emoji);

  final String storageValue;
  final String label;
  final String emoji;

  static DiaryMood? fromStorage(String? value) {
    if (value == null || value.isEmpty) return null;
    for (final mood in values) {
      if (mood.storageValue == value) return mood;
    }
    return null;
  }
}

/// Immutable representation of a persisted personal diary entry.
class DiaryEntry {
  const DiaryEntry({
    required this.id,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.mood,
  });

  final int id;
  final String title;
  final String content;
  final DiaryMood? mood;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// True when the entry was modified after initial creation.
  bool get isEdited =>
      updatedAt.difference(createdAt).inSeconds.abs() >= 2;

  /// Short normalized preview snippet for list cards.
  String get preview {
    final normalized = content.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.isEmpty) return 'No content';
    if (normalized.length <= 120) return normalized;
    return '${normalized.substring(0, 117).trimRight()}…';
  }

  /// Deterministic local word count.
  int get wordCount {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).length;
  }
}

/// Input payload used when creating or updating a diary entry.
class DiaryDraft {
  const DiaryDraft({
    this.title = '',
    required this.content,
    this.mood,
  });

  final String title;
  final String content;
  final DiaryMood? mood;
}

/// Pure local, non-AI title derivation from the first meaningful words of an
/// entry when the user leaves the title field blank.
abstract final class DiaryTitleGenerator {
  static const int maxTitleLength = 160;
  static const int _autoMaxWords = 6;
  static const int _autoMaxChars = 48;

  static String deriveTitle({
    required String title,
    required String content,
  }) {
    final explicit = title.trim();
    if (explicit.isNotEmpty) {
      return explicit.length <= maxTitleLength
          ? explicit
          : explicit.substring(0, maxTitleLength).trimRight();
    }

    final lines = content.split(RegExp(r'[\r\n]+'));
    String firstNonEmpty = '';
    for (final line in lines) {
      final candidate = line.trim();
      if (candidate.isNotEmpty) {
        firstNonEmpty = candidate;
        break;
      }
    }
    if (firstNonEmpty.isEmpty) return 'Untitled entry';

    // Strip leading markdown/list punctuation for cleaner auto-titles.
    final cleaned = firstNonEmpty
        .replaceFirst(RegExp(r'^[-*•#>\d.)\s]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final source = cleaned.isEmpty ? firstNonEmpty : cleaned;

    // Stop at the first sentence delimiter if reasonably short.
    final sentenceMatch = RegExp(r'^([^.!?]+)[.!?]').firstMatch(source);
    final phrase = sentenceMatch != null ? sentenceMatch.group(1)!.trim() : source;

    final words = phrase.split(' ');
    var result = words.take(_autoMaxWords).join(' ');
    if (result.length > _autoMaxChars) {
      result = result.substring(0, _autoMaxChars).trimRight();
      final lastSpace = result.lastIndexOf(' ');
      if (lastSpace > 12) {
        result = result.substring(0, lastSpace);
      }
    }
    result = result.replaceAll(RegExp(r'[,;:\-–—]+$'), '').trim();
    if (result.isEmpty) return 'Untitled entry';
    return result[0].toUpperCase() + result.substring(1);
  }
}

/// Pure local text helper for appending recognized speech transcripts cleanly.
abstract final class DiaryTextFormatter {
  static String appendTranscript({
    required String existing,
    required String transcript,
  }) {
    final spoken = transcript.trim();
    if (spoken.isEmpty) return existing;

    final formatted = _capitalizeStart(spoken);
    if (existing.trim().isEmpty) {
      return formatted;
    }

    final endsWithNewline = existing.endsWith('\n');
    final endsWithSpace = existing.endsWith(' ');
    final trimmedEnd = existing.trimRight();
    final needsCapital = RegExp(r'[.!?]$').hasMatch(trimmedEnd);
    final piece = needsCapital ? formatted : spoken;

    if (endsWithNewline || endsWithSpace) {
      return '$existing$piece';
    }
    return '$existing $piece';
  }

  static String _capitalizeStart(String text) {
    if (text.isEmpty) return text;
    return text[0].toUpperCase() + text.substring(1);
  }
}
