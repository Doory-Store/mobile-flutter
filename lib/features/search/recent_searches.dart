import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/account/account_api.dart';
import '../../data/account/account_scope.dart';
import '../../data/favorites/favorites_controller.dart';
import '../../data/repositories/providers.dart';
import '../account/local_preferences.dart';

/// Recent search words, newest first.
///
/// * Guest: kept on this device under [storageKey].
/// * Signed in: the account's list from `GET /search/suggest` (`recent`,
///   recorded by the server on every `GET /search` sent with the token),
///   in memory only. The guest list is left as it is for the guest (there
///   is no endpoint to add terms to the account).
///
/// BACKEND: AVAILABLE GET /search/suggest → recent[] (per signed-in buyer).
/// BACKEND: MISSING delete / clear recent searches: signed in, «حذف» and
/// «مسح» hide the terms on this device only ([hiddenKey], per account).
class RecentSearches extends Notifier<List<String>> {
  static const _max = 10;
  static const _maxHidden = 50;
  static String get storageKey => 'doory.mock.$recentSearchesKey.v1';
  static String hiddenKey(int userId) => 'doory.search.hidden.u$userId';

  int? _userId;
  int _generation = 0;

  @override
  List<String> build() {
    final userId = ref.watch(accountUserIdProvider);
    final prefs = ref.watch(sharedPreferencesProvider);
    _userId = userId;
    final generation = ++_generation;
    if (userId == null) {
      return prefs.getStringList(storageKey) ?? const <String>[];
    }
    Future.microtask(() => _loadAccount(userId, generation));
    return const <String>[];
  }

  Future<void> _loadAccount(int userId, int generation) async {
    try {
      final result = await ref.read(accountApiProvider).suggest('');
      if (generation != _generation) return;
      final hidden = _hidden(userId);
      state = [
        for (final item in result.recent)
          if (!hidden.contains(item)) item,
      ].take(_max).toList();
    } catch (_) {
      // Keeps the empty list; searching still works.
    }
  }

  Set<String> _hidden(int userId) =>
      ref
          .read(sharedPreferencesProvider)
          .getStringList(hiddenKey(userId))
          ?.toSet() ??
      <String>{};

  Future<void> _setHidden(int userId, Set<String> next) async {
    final list = next.toList();
    await ref
        .read(sharedPreferencesProvider)
        .setStringList(
          hiddenKey(userId),
          list.length > _maxHidden
              ? list.sublist(list.length - _maxHidden)
              : list,
        );
  }

  Future<void> add(String query) async {
    final value = query.trim();
    if (value.isEmpty) return;
    final next = [
      value,
      for (final item in state)
        if (item != value) item,
    ].take(_max).toList();
    final userId = _userId;
    if (userId != null) {
      // The server records it with the search itself.
      state = next;
      final hidden = _hidden(userId);
      if (hidden.remove(value)) await _setHidden(userId, hidden);
      return;
    }
    await _save(next);
  }

  Future<void> remove(String query) async {
    final next = [
      for (final item in state)
        if (item != query) item,
    ];
    final userId = _userId;
    if (userId != null) {
      state = next;
      await _setHidden(userId, {..._hidden(userId), query});
      return;
    }
    await _save(next);
  }

  Future<void> clear() async {
    final userId = _userId;
    if (userId != null) {
      final all = {..._hidden(userId), ...state};
      state = const <String>[];
      await _setHidden(userId, all);
      return;
    }
    await _save(const <String>[]);
  }

  Future<void> _save(List<String> next) async {
    state = next;
    await ref.read(sharedPreferencesProvider).setStringList(storageKey, next);
  }
}

/// `GET /search/suggest?q=` while typing: product, category and store
/// names. Null when there is no API or the call fails (the screen then
/// builds suggestions on the device only).
// BACKEND: AVAILABLE GET /search/suggest (public; optional Bearer).
final searchSuggestProvider = FutureProvider.autoDispose
    .family<SearchSuggestions?, String>((ref, query) async {
      if (query.trim().isEmpty) return null;
      if (!ref.watch(appConfigProvider).hasBaseUrl) return null;
      ref.watch(accountUserIdProvider);
      try {
        return await ref.read(accountApiProvider).suggest(query);
      } catch (_) {
        return null;
      }
    });

final recentSearchesProvider = NotifierProvider<RecentSearches, List<String>>(
  RecentSearches.new,
);

/// «عمليات بحث مقترحة»: a fixed sample list shown with the red «غير مدعوم» label.
/// BACKEND: MISSING popular/trending search terms endpoint (GET /search/suggest returns products, categories, stores, recent only)
const popularSearches = <String>[
  'توصيل مجاني',
  'زيت زيتون',
  'خبز',
  'أجبان',
  'حلويات',
  'منظفات',
  'قهوة',
  'مكسرات',
];
