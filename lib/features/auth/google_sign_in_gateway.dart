import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// The Web ("server") OAuth client ID from Muaz's Google Cloud project, passed
/// at build time:
///
///   `flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=<web-client-id>`
///
/// PLACEHOLDER: empty in this repo on purpose (no IDs or secrets are
/// committed). Empty means Google sign-in shows «غير مفعّل». See
/// BACKEND_HOOKS.md › «Google sign-in setup».
const googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

/// iOS only (low priority, not set up): the iOS OAuth client ID. iOS also
/// needs the reversed client ID as a URL scheme in ios/Runner/Info.plist.
const googleIosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

/// Gets a Google ID token for `POST /auth/social/google`. Swapped for a fake
/// in tests. Never logs the token or the account.
abstract interface class GoogleIdTokenSource {
  /// False when the client IDs are not configured for this platform: the
  /// button then shows «غير مفعّل» and nothing is called.
  bool get configured;

  /// Shows the Google account picker. Returns the ID token, or null when the
  /// buyer cancels.
  Future<String?> idToken();

  /// Forgets the picked account so the next sign-in shows the picker again.
  Future<void> signOut();
}

/// Thrown when Google hands back no ID token (misconfigured client).
class GoogleSignInUnavailable implements Exception {
  const GoogleSignInUnavailable();
}

/// The `google_sign_in` 7.x plugin (Credential Manager on Android).
class PluginGoogleIdTokenSource implements GoogleIdTokenSource {
  PluginGoogleIdTokenSource({
    this.serverClientId = googleServerClientId,
    this.iosClientId = googleIosClientId,
  });

  final String serverClientId;
  final String iosClientId;
  Future<void>? _init;

  @override
  bool get configured {
    if (kIsWeb || serverClientId.isEmpty) return false;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => true,
      TargetPlatform.iOS => iosClientId.isNotEmpty,
      _ => false,
    };
  }

  Future<void> _ready() => _init ??= GoogleSignIn.instance.initialize(
    serverClientId: serverClientId,
    clientId: defaultTargetPlatform == TargetPlatform.iOS ? iosClientId : null,
  );

  @override
  Future<String?> idToken() async {
    if (!configured) throw const GoogleSignInUnavailable();
    await _ready();
    if (!GoogleSignIn.instance.supportsAuthenticate()) {
      throw const GoogleSignInUnavailable();
    }
    try {
      final account = await GoogleSignIn.instance.authenticate();
      final token = account.authentication.idToken;
      if (token == null || token.isEmpty) {
        throw const GoogleSignInUnavailable();
      }
      return token;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      throw const GoogleSignInUnavailable();
    }
  }

  @override
  Future<void> signOut() async {
    if (!configured || _init == null) return;
    try {
      await _init;
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Best effort: the Doory token is what matters, and it is cleared.
    }
  }
}

final googleIdTokenSourceProvider = Provider<GoogleIdTokenSource>(
  (ref) => PluginGoogleIdTokenSource(),
);
