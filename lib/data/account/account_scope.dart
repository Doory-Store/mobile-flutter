import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../features/auth/session_controller.dart';
import '../repositories/providers.dart';
import 'account_api.dart';

/// The signed-in buyer whose account data the app shows, or null for a
/// guest (and for the sample session of builds with no API).
///
/// Every account-backed controller watches this, so its state is rebuilt
/// from scratch whenever the user changes: a guest never sees server data,
/// and account B never sees anything loaded for account A.
final accountUserIdProvider = Provider<int?>((ref) {
  return ref.watch(
    sessionProvider.select((s) => s.signedIn && !s.sample ? s.user?.id : null),
  );
});

/// Live account endpoints (favorites, watches, follows, notifications,
/// cart, suggestions). Rebuilt with the transports.
final accountApiProvider = Provider<AccountApi>((ref) {
  return AccountApi(
    ref.watch(apiTransportProvider),
    ref.watch(authTransportProvider),
  );
});

/// The last account sync failure to tell the shopper about (a toast in the
/// shell). Each event is a new object so the same text shows twice.
class AccountNotice {
  AccountNotice(this.message);

  final String message;
}

/// Reset on every account change, so a failure of account A never shows
/// after A has left.
final accountNoticeProvider = StateProvider<AccountNotice?>((ref) {
  ref.watch(accountUserIdProvider);
  return null;
});

/// Reports a failed account write after the caller's own toast (a timer
/// turn later), so the failure is the message left on screen.
void postAccountNotice(Ref ref, Object error) {
  final notice = AccountNotice(accountErrorMessage(error));
  final owner = ref.read(accountUserIdProvider);
  Timer.run(() {
    try {
      // A late failure of account A is not shown to a guest or to B.
      if (ref.read(accountUserIdProvider) != owner) return;
      ref.read(accountNoticeProvider.notifier).state = notice;
    } catch (_) {}
  });
}

/// Shopper-facing text for a failed account call. 401 is handled by the
/// auth interceptor (the session ends); 422 carries the server's reason;
/// 429 asks to wait.
String accountErrorMessage(Object error) {
  if (error is ApiException) {
    switch (error.kind) {
      case ApiFailureKind.rateLimited:
        final wait = error.retryAfter?.inSeconds;
        return wait != null && wait > 0
            ? 'طلبات كثيرة. حاول بعد $wait ثانية.'
            : 'طلبات كثيرة. حاول بعد قليل.';
      case ApiFailureKind.validation:
      case ApiFailureKind.notFound:
      case ApiFailureKind.forbidden:
        final field = error.fieldErrors.values.firstOrNull;
        final text = field ?? error.message;
        return text.trim().isEmpty ? 'تعذّر حفظ التغيير.' : text;
      case ApiFailureKind.unauthorized:
        return 'انتهت الجلسة. سجّل الدخول من جديد.';
      case ApiFailureKind.network:
        return 'لا يوجد اتصال. لم يُحفظ التغيير.';
      case ApiFailureKind.server:
      case ApiFailureKind.unknown:
        return 'تعذّر حفظ التغيير. حاول مرة أخرى.';
    }
  }
  return 'تعذّر حفظ التغيير. حاول مرة أخرى.';
}

/// True when a failed merge item should be dropped from the guest store
/// instead of retried at the next sign-in: the server refused it for good
/// (product or store gone, not allowed). Network, 5xx, 429 and 401 keep it.
bool isPermanentRejection(Object error) {
  if (error is! ApiException) return false;
  return switch (error.kind) {
    ApiFailureKind.validation ||
    ApiFailureKind.notFound ||
    ApiFailureKind.forbidden => true,
    _ => false,
  };
}

/// Sign-in ends merges early: no point in sending more with no token.
bool isSessionGone(Object error) =>
    error is ApiException && error.kind == ApiFailureKind.unauthorized;
