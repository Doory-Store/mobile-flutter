import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/account/account_lists.dart';
import '../../data/account/account_scope.dart';
import '../../data/favorites/favorites_controller.dart';
import '../../data/models/catalog_models.dart';
import '../account/local_preferences.dart';
import 'session_controller.dart';

/// What a guest tapped before being sent to login, done once after a
/// successful sign-in from that login screen, for the account that signed in.
sealed class PendingAccountAction {
  const PendingAccountAction();
}

/// Save [card] to favorites (never removes: a guest could only add).
class PendingFavorite extends PendingAccountAction {
  const PendingFavorite(
    this.card, {
    this.categoryId,
    this.categoryName,
    this.shareUrl,
  });

  final ProductCardModel card;
  final int? categoryId;
  final String? categoryName;
  final String? shareUrl;
}

/// Follow the store [slug] (never unfollows).
class PendingFollow extends PendingAccountAction {
  const PendingFollow(this.slug);

  final String slug;
}

/// Holds at most one [PendingAccountAction]. A new gate replaces it; a login
/// not opened by a gate drops it; it expires after [ttl].
class PendingAccountActions extends Notifier<PendingAccountAction?> {
  static const ttl = Duration(minutes: 30);

  /// How long to wait for the new account's lists before acting anyway.
  static const loadWait = Duration(seconds: 15);

  DateTime? _at;

  @override
  PendingAccountAction? build() => null;

  void hold(PendingAccountAction? action) {
    if (action == null && state == null) return;
    state = action;
    _at = action == null ? null : DateTime.now();
  }

  void drop() => hold(null);

  /// Runs the held action for [userId] (the buyer who just signed in) and
  /// clears it. Returns true when an action ran. Skipped when the account
  /// changed meanwhile or the action is older than [ttl].
  Future<bool> runFor(int? userId) async {
    final action = state;
    final at = _at;
    drop();
    if (action == null || userId == null) return false;
    if (at != null && DateTime.now().difference(at) > ttl) return false;
    if (ref.read(accountUserIdProvider) != userId) return false;
    switch (action) {
      case PendingFavorite():
        // Build the new account's list and let its first load finish, so
        // the add is not overwritten by the server list.
        ref.read(favoriteEntriesProvider);
        await _settle();
        await _waitFor(
          favoritesSyncProvider,
          (status) => status != AccountSync.loading,
        );
        if (ref.read(accountUserIdProvider) != userId) return false;
        final notifier = ref.read(favoriteEntriesProvider.notifier);
        if (!notifier.contains(action.card.id)) {
          await notifier.toggle(
            action.card,
            categoryId: action.categoryId,
            categoryName: action.categoryName,
            shareUrl: action.shareUrl,
          );
        }
      case PendingFollow():
        ref.read(accountListsProvider);
        await _settle();
        await _waitFor(accountListsProvider, (lists) => lists.loaded);
        if (ref.read(accountUserIdProvider) != userId) return false;
        final notifier = ref.read(
          localIdSetProvider(followedStoresKey).notifier,
        );
        if (!notifier.contains(action.slug)) await notifier.toggle(action.slug);
    }
    return true;
  }

  static Future<void> _settle() async {
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> _waitFor<T>(
    ProviderListenable<T> provider,
    bool Function(T value) ready,
  ) async {
    if (ready(ref.read(provider))) return;
    final done = Completer<void>();
    final sub = ref.listen<T>(provider, (_, next) {
      if (ready(next) && !done.isCompleted) done.complete();
    });
    final timer = Timer(loadWait, () {
      if (!done.isCompleted) done.complete();
    });
    try {
      await done.future;
    } finally {
      timer.cancel();
      sub.close();
    }
  }
}

final pendingAccountActionProvider =
    NotifierProvider<PendingAccountActions, PendingAccountAction?>(
      PendingAccountActions.new,
    );

/// The login location a gate opens: `back=1` makes a successful sign-in pop
/// back to the page (and run the pending action); `next` is the page, used
/// when there is nothing to pop.
String gateLoginLocation(String? here) => Uri(
  path: '/login',
  queryParameters: {'next': ?here, 'back': '1'},
).toString();

/// Account-only actions (favorites hearts, follow/unfollow store): true when
/// a buyer is signed in. A guest writes nothing: login opens over the page
/// with [then] held, and after signing in the shopper is back on the page
/// with [then] done for the new account. While the stored session is being
/// checked the tap does nothing.
///
/// The cart and checkout are never gated.
bool requireAccount(
  BuildContext context,
  WidgetRef ref, {
  PendingAccountAction? then,
}) {
  final session = ref.read(sessionProvider);
  if (session.signedIn) return true;
  if (session.restoring) return false;
  ref.read(pendingAccountActionProvider.notifier).hold(then);
  String? here;
  try {
    final uri = GoRouterState.of(context).uri.toString();
    if (uri.startsWith('/') && !uri.startsWith('/login')) here = uri;
  } catch (_) {}
  try {
    GoRouter.of(context).push(gateLoginLocation(here));
  } catch (_) {
    // No router (a bare widget): nothing is written either way.
  }
  return false;
}
