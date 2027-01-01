import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/diary_models.dart';
import '../repositories/diary_repository.dart';
import '../services/offline_speech_service.dart';
import 'database_provider.dart';

/// Current local search query for the Personal Diary screen.
class DiarySearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String value) {
    state = value;
  }

  void clear() {
    state = '';
  }
}

final diarySearchQueryProvider =
    NotifierProvider<DiarySearchQueryNotifier, String>(
      DiarySearchQueryNotifier.new,
    );

/// Watches personal diary entries from the local encrypted database, filtered
/// locally when a search query is active.
final diaryEntriesProvider = StreamProvider<List<DiaryEntry>>((ref) {
  final query = ref.watch(diarySearchQueryProvider);
  return ref.watch(diaryRepositoryProvider).watchEntries(query: query);
});

/// Watches a single diary entry by [id].
final diaryEntryDetailProvider =
    StreamProvider.family<DiaryEntry?, int>((ref, id) {
      return ref.watch(diaryRepositoryProvider).watchEntryById(id);
    });

/// Command controller delegating all diary mutations to [DiaryRepository].
class DiaryController {
  DiaryController(this._repository);

  final DiaryRepository _repository;

  Future<int> createEntry(DiaryDraft draft) {
    return _repository.createEntry(draft);
  }

  Future<bool> updateEntry({
    required int id,
    required DiaryDraft draft,
  }) {
    return _repository.updateEntry(id: id, draft: draft);
  }

  Future<bool> deleteEntry(int id) {
    return _repository.deleteEntry(id);
  }
}

final diaryControllerProvider = Provider<DiaryController>((ref) {
  return DiaryController(ref.watch(diaryRepositoryProvider));
});

/// On-device offline speech service (overridable in tests & browser preview).
final offlineSpeechServiceProvider = Provider<OfflineSpeechService>((ref) {
  return AndroidOfflineSpeechService();
});

/// Cached availability check for strictly on-device offline voice input.
final offlineSpeechAvailabilityProvider =
    FutureProvider<OfflineSpeechAvailability>((ref) {
      return ref.watch(offlineSpeechServiceProvider).checkAvailability();
    });
