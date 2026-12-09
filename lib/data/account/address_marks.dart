import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../favorites/favorites_controller.dart';

/// «علامة مميزة» per saved address, kept on the device only (MD-25).
///
/// BACKEND: MISSING. `POST/PATCH /addresses` accept only `lat`, `lng`,
/// `landmark` and `label`. The app already sends «تفاصيل العنوان» /
/// «وصف المكان» as `landmark`, so there is no server field left for a
/// separate landmark. The value never leaves the phone and no unknown key
/// is sent; the forms show it with a red «تجريبي — غير مدعوم في الخادم».
/// Stored as `{addressId: text}` under [storageKey].
class AddressMarksController extends Notifier<Map<int, String>> {
  static const storageKey = 'doory.address.marks.v1';

  /// Longest kept value.
  static const maxLength = 120;

  @override
  Map<int, String> build() {
    final raw = ref.watch(sharedPreferencesProvider).getString(storageKey);
    try {
      final json = raw == null ? null : jsonDecode(raw);
      if (json is! Map) return const {};
      return {
        for (final entry in json.entries)
          if (int.tryParse('${entry.key}') != null &&
              '${entry.value}'.trim().isNotEmpty)
            int.parse('${entry.key}'): '${entry.value}',
      };
    } catch (_) {
      return const {};
    }
  }

  String of(int id) => state[id] ?? '';

  /// Saves [text] for [id]; an empty text drops it.
  Future<void> set(int id, String text) async {
    final value = text.trim();
    final next = Map<int, String>.of(state);
    if (value.isEmpty) {
      if (!next.containsKey(id)) return;
      next.remove(id);
    } else {
      next[id] = value.length > maxLength
          ? value.substring(0, maxLength)
          : value;
    }
    state = next;
    await _write(next);
  }

  Future<void> remove(int id) => set(id, '');

  Future<void> _write(Map<int, String> map) {
    final prefs = ref.read(sharedPreferencesProvider);
    if (map.isEmpty) return prefs.remove(storageKey);
    return prefs.setString(
      storageKey,
      jsonEncode({for (final e in map.entries) '${e.key}': e.value}),
    );
  }
}

final addressMarksProvider =
    NotifierProvider<AddressMarksController, Map<int, String>>(
      AddressMarksController.new,
    );
