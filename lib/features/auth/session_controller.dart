import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/network/auth_token.dart';
import '../../data/favorites/favorites_controller.dart';
import '../../data/models/commerce_models.dart';
import '../../data/repositories/commerce/commerce_contracts.dart';
import '../../data/repositories/commerce/commerce_providers.dart';
import '../../data/repositories/providers.dart';
import 'google_sign_in_gateway.dart';

enum AuthStatus {
  /// A stored token is being checked with GET /me (app start).
  restoring,
  guest,
  signedIn,
}

class SessionState {
  const SessionState({
    this.user,
    this.sample = true,
    this.status = AuthStatus.guest,
  });

  final BuyerUser? user;
  final bool sample;
  final AuthStatus status;

  bool get signedIn => status == AuthStatus.signedIn && user != null;
  bool get restoring => status == AuthStatus.restoring;
}

/// The buyer session.
///
/// The Sanctum token lives only in the secure store ([AuthTokenHolder] /
/// [TokenStore]); this state holds just the user from `GET /me` (or the
/// login response) in memory. At start-up a stored token is checked with
/// `GET /me`: a 401 clears it (via `AuthInterceptor`) and the app is a guest.
/// Any later 401 does the same. Logout always clears the token locally.
// BACKEND: AVAILABLE Sanctum Bearer auth (POST /auth/otp, /auth/otp/verify,
// /auth/login, /auth/social/google, /auth/logout, GET/PATCH /me,
// PATCH /me/credentials, GET/DELETE /me/sessions, /me/phone-change/*,
// POST /me/data-requests)
class SessionController extends Notifier<SessionState> {
  /// Old sample session (user JSON in SharedPreferences). Removed on start:
  /// nothing about the session is kept in SharedPreferences any more.
  static const legacyStorageKey = 'doory.mock.session.v1';

  late AuthTokenHolder _tokens;

  @override
  SessionState build() {
    final sample = ref.watch(authRepositoryProvider).isSample;
    _tokens = ref.watch(authTokenHolderProvider);
    _tokens.addListener(_onTokenChanged);
    ref.onDispose(() => _tokens.removeListener(_onTokenChanged));
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.containsKey(legacyStorageKey)) {
      unawaited(prefs.remove(legacyStorageKey));
    }
    if (_tokens.loaded && !_tokens.hasToken) {
      return SessionState(sample: sample);
    }
    Future.microtask(restore);
    return SessionState(sample: sample, status: AuthStatus.restoring);
  }

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  /// A 401 (or a logout elsewhere in the app) dropped the token.
  void _onTokenChanged() {
    if (!_tokens.hasToken && state.status != AuthStatus.guest) {
      state = SessionState(sample: state.sample);
    }
  }

  /// Reads the stored token and, if there is one, loads the user.
  Future<void> restore() async {
    final token = await _tokens.load();
    // A login or logout that finished first wins.
    if (state.status != AuthStatus.restoring) return;
    if (token == null) {
      state = SessionState(sample: state.sample);
      return;
    }
    try {
      final user = await _repo.me();
      if (state.status != AuthStatus.restoring) return;
      if (!_tokens.hasToken) return; // cleared meanwhile
      state = SessionState(
        user: user,
        sample: state.sample,
        status: AuthStatus.signedIn,
      );
    } on ApiException catch (error) {
      if (state.status != AuthStatus.restoring) return;
      if (error.kind == ApiFailureKind.unauthorized) {
        await _tokens.clear();
        state = SessionState(sample: state.sample);
      } else {
        // Offline or server trouble: keep the token for the next start, act
        // as a guest for now.
        state = SessionState(sample: state.sample);
      }
    } on DomainRejection {
      if (state.status != AuthStatus.restoring) return;
      await _tokens.clear();
      state = SessionState(sample: state.sample);
    }
  }

  /// `POST /auth/otp`; [purpose] is `login` or `checkout` (guest checkout).
  Future<OtpChallenge> requestOtp(String phone, {String purpose = 'login'}) =>
      _repo.requestOtp(phone, purpose: purpose);

  /// `POST /auth/otp/verify`; stores the token and signs in.
  Future<BuyerUser> verifyOtp(
    String phone,
    String code, {
    String? referralCode,
    String purpose = 'login',
  }) async {
    final session = await _repo.verifyOtp(
      phone,
      code,
      referralCode: referralCode,
      purpose: purpose,
    );
    await signIn(session);
    return session.user;
  }

  /// `POST /auth/login`; stores the token and signs in.
  Future<BuyerUser> loginWithPassword(String phone, String password) async {
    final session = await _repo.loginWithPassword(phone, password);
    await signIn(session);
    return session.user;
  }

  /// `POST /auth/social/google {id_token}`; stores the token and signs in.
  Future<BuyerUser> loginWithGoogle(String idToken) async {
    final session = await _repo.socialLogin('google', idToken);
    await signIn(session);
    return session.user;
  }

  /// The Sanctum token id of this device («5|…» → 5), to mark it in
  /// `GET /me/sessions`. Null for a token without an id prefix.
  int? get currentTokenId {
    final token = _tokens.token;
    if (token == null) return null;
    final bar = token.indexOf('|');
    if (bar <= 0) return null;
    return int.tryParse(token.substring(0, bar));
  }

  void _setUser(BuyerUser user) {
    if (state.status != AuthStatus.signedIn) return;
    state = SessionState(
      user: user,
      sample: state.sample,
      status: AuthStatus.signedIn,
    );
  }

  /// `PATCH /me/credentials`.
  Future<BuyerUser> updateCredentials({String? email, String? password}) async {
    final updated = await _repo.updateCredentials(
      email: email,
      password: password,
    );
    final current = state.user;
    _setUser(
      current == null
          ? updated
          : current.copyWith(
              email: updated.email,
              phone: updated.phone.isEmpty ? null : updated.phone,
            ),
    );
    return updated;
  }

  Future<List<BuyerSessionInfo>> sessions() => _repo.sessions();

  /// `DELETE /me/sessions/{id}`. Revoking this device's own token signs out
  /// here too (no `/auth/logout`: the token is already gone).
  Future<void> revokeSession(int tokenId) async {
    final own = tokenId == currentTokenId;
    await _repo.revokeSession(tokenId);
    if (own) await _endLocally();
  }

  Future<OtpChallenge> requestPhoneChangeOld() =>
      _repo.requestPhoneChangeOld(state.user?.phone ?? '');

  Future<OtpChallenge> requestPhoneChangeNew(String phone) =>
      _repo.requestPhoneChangeNew(phone);

  Future<String> completePhoneChange(
    String newPhone,
    String oldCode,
    String newCode,
  ) async {
    final phone = await _repo.completePhoneChange(newPhone, oldCode, newCode);
    final current = state.user;
    if (current != null) _setUser(current.copyWith(phone: phone));
    return phone;
  }

  Future<ReferralInfo> referral() => _repo.referral();

  bool get supportsAccountDeletion => _repo.supportsAccountDeletion;

  /// `POST /me/data-requests {type: deletion}`, then signs out.
  Future<void> requestAccountDeletion() async {
    await _repo.requestAccountDeletion();
    await signOut();
  }

  Future<void> _endLocally() async {
    await _tokens.clear();
    state = SessionState(sample: state.sample);
    unawaited(ref.read(googleIdTokenSourceProvider).signOut());
  }

  Future<void> signIn(BuyerSession session) async {
    await _tokens.save(session.token);
    state = SessionState(
      user: session.user,
      sample: state.sample,
      status: AuthStatus.signedIn,
    );
  }

  Future<void> updateName(String name) async {
    final user = await _repo.updateName(name);
    final current = state.user;
    state = SessionState(
      user: current == null ? user : current.copyWith(name: user.name),
      sample: state.sample,
      status: state.status,
    );
  }

  /// `POST /auth/logout`, then ALWAYS clears the token, even when the call
  /// fails (offline, 401, 5xx).
  Future<void> signOut() async {
    try {
      if (_tokens.hasToken) await _repo.logout();
    } catch (_) {
      // The local sign-out still happens.
    } finally {
      await _endLocally();
    }
  }
}

final sessionProvider = NotifierProvider<SessionController, SessionState>(
  SessionController.new,
);

/// Syrian mobile numbers: 09XXXXXXXX, 9XXXXXXXX, or +9639XXXXXXXX.
/// Returns the E.164 form (+9639…) or null when the input is not a mobile.
String? normalizeSyrianMobile(String input) {
  final digits = input.replaceAll(RegExp(r'[\s\-()]'), '');
  final western = digits.replaceAllMapped(
    RegExp('[٠-٩]'),
    (match) => '${match.group(0)!.codeUnitAt(0) - 0x0660}',
  );
  final patterns = <RegExp, int>{
    RegExp(r'^\+9639\d{8}$'): 4,
    RegExp(r'^009639\d{8}$'): 5,
    RegExp(r'^9639\d{8}$'): 3,
    RegExp(r'^09\d{8}$'): 1,
    RegExp(r'^9\d{8}$'): 0,
  };
  for (final entry in patterns.entries) {
    if (entry.key.hasMatch(western)) {
      return '+963${western.substring(entry.value)}';
    }
  }
  return null;
}

/// «+963 944 111 222» for display.
String formatPhone(String e164) {
  if (!e164.startsWith('+963') || e164.length != 13) return e164;
  final rest = e164.substring(4);
  return '\u2066+963 ${rest.substring(0, 3)} ${rest.substring(3, 6)} ${rest.substring(6)}\u2069';
}
