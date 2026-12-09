import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/account/account_lists.dart';
import '../../data/account/account_scope.dart';
import '../../data/favorites/favorites_controller.dart';
import '../auth/session_controller.dart';

/// A set of ids: followed stores (slugs), price and stock watches
/// (product ids), and other device lists.
///
/// A guest's watch sets are kept on the device. Followed stores need an
/// account: for a guest that set is empty and toggles are refused (the
/// follow buttons send the shopper to login first, see `requireAccount` in
/// `features/auth/account_gate.dart`); a device set saved by an older build
/// is merged at the next sign-in. Once signed in, the [accountBackedKeys]
/// sets come from the account ([accountListsProvider]) and toggles go to
/// the server; the device store is never filled with server data.
class LocalIdSet extends FamilyNotifier<Set<String>, String> {
  static String storageKeyFor(String key) => 'doory.mock.$key.v1';

  String get _key => storageKeyFor(arg);

  bool get _accountBacked =>
      accountBackedKeys.contains(arg) &&
      ref.read(accountUserIdProvider) != null;

  /// Followed stores of a signed-out shopper (not the no-API sample).
  bool get _guestFollows =>
      arg == followedStoresKey && !ref.read(sessionProvider).signedIn;

  @override
  Set<String> build(String arg) {
    if (accountBackedKeys.contains(arg) &&
        ref.watch(accountUserIdProvider) != null) {
      return ref.watch(accountListsProvider.select((s) => s.idsFor(arg)));
    }
    if (arg == followedStoresKey &&
        !ref.watch(sessionProvider.select((s) => s.signedIn))) {
      return <String>{};
    }
    return ref.watch(sharedPreferencesProvider).getStringList(_key)?.toSet() ??
        <String>{};
  }

  bool contains(String id) => state.contains(id);

  /// Returns true when [id] is now in the set.
  Future<bool> toggle(String id) async {
    if (_guestFollows) return false;
    if (_accountBacked) {
      return ref.read(accountListsProvider.notifier).toggle(arg, id);
    }
    final next = {...state};
    final added = next.add(id);
    if (!added) next.remove(id);
    state = next;
    await ref
        .read(sharedPreferencesProvider)
        .setStringList(_key, next.toList());
    return added;
  }
}

final localIdSetProvider =
    NotifierProvider.family<LocalIdSet, Set<String>, String>(LocalIdSet.new);

const followedStoresKey = 'followed-stores';
const priceWatchesKey = 'price-watches';
const stockWatchesKey = 'stock-watches';
const recentSearchesKey = 'recent-searches';
const browsingHistoryKey = 'browsing-history';

/// On/off switch of browsing history (default on). Stored without the
/// `doory.mock.` prefix: it is a real preference, not demo data.
const browsingHistoryEnabledKey = 'doory.browsing-history-enabled';
