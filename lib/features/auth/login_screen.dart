import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart' show safeNext;
import '../../core/l10n/auth_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/commerce_models.dart';
import '../../data/repositories/commerce/commerce_contracts.dart';
import '../../data/repositories/commerce/commerce_providers.dart';
import 'account_gate.dart';
import 'google_sign_in_gateway.dart';
import 'session_controller.dart';

enum LoginMode { otp, password }

/// Sign in / sign up (Trendyol style): phone with a fixed +963 prefix, then a
/// 6-digit code with a countdown from `expires_in`; or phone + password.
/// A buyer account is created on the first verified phone.
///
/// Nothing on this screen is logged: not the phone, the code, the password
/// or the token. 422 errors show under their field; a 429 disables the
/// button for `Retry-After` seconds.
// BACKEND: AVAILABLE POST /auth/otp, POST /auth/otp/verify, POST /auth/login,
// POST /auth/social/google
// BACKEND: MISSING OTP delivery over WhatsApp (not live; test servers return
// simulation_code, auto-filled in debug builds only)
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({this.next, this.fromGate = false, super.key});

  /// Where to go after signing in (`/login?next=/orders`).
  final String? next;

  /// Opened over a page by an account-only action (`back=1`, a guest's
  /// heart or follow): signing in pops back to that page and does the held
  /// action ([PendingAccountActions]) for the new account.
  final bool fromGate;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _referral = TextEditingController();

  LoginMode _mode = LoginMode.otp;
  OtpChallenge? _challenge;
  bool _busy = false;
  bool _obscure = true;
  bool _showReferral = false;

  /// Field → message (422 `errors`, or local checks).
  Map<String, String> _fieldErrors = const {};
  String? _error;

  int _expiresLeft = 0;
  Timer? _expiryTimer;

  int _cooldown = 0;
  Timer? _cooldownTimer;

  late final PendingAccountActions _pending = ref.read(
    pendingAccountActionProvider.notifier,
  );

  @override
  void initState() {
    super.initState();
    // A login not opened by a gate never runs an older held action (after
    // the frame: a provider cannot change while the tree builds).
    if (!widget.fromGate) Future.microtask(_pending.drop);
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    _cooldownTimer?.cancel();
    _phone.dispose();
    _password.dispose();
    _code.dispose();
    _referral.dispose();
    super.dispose();
  }

  bool get _locked => _busy || _cooldown > 0;

  void _startExpiry(int seconds) {
    _expiryTimer?.cancel();
    setState(() => _expiresLeft = seconds);
    _expiryTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _expiresLeft = _expiresLeft > 0 ? _expiresLeft - 1 : 0);
      if (_expiresLeft == 0) timer.cancel();
    });
  }

  void _startCooldown(Duration duration) {
    _cooldownTimer?.cancel();
    final seconds = duration.inSeconds <= 0 ? 1 : duration.inSeconds;
    setState(() => _cooldown = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _cooldown = _cooldown > 0 ? _cooldown - 1 : 0);
      if (_cooldown == 0) timer.cancel();
    });
  }

  void _clearErrors() {
    _fieldErrors = const {};
    _error = null;
  }

  /// Maps a failure to inline field errors / a message. Never logs.
  void _handle(Object error) {
    if (!mounted) return;
    setState(() {
      if (error is ApiException) {
        switch (error.kind) {
          case ApiFailureKind.validation:
            final fields = <String, String>{};
            error.fieldErrors.forEach((key, value) {
              if (key == 'credentials') {
                fields['password'] = AuthStrings.invalidCredentials;
              } else {
                fields[key] = value;
              }
            });
            _fieldErrors = fields;
            _error = fields.isEmpty
                ? (error.message.isEmpty ? AuthStrings.failed : error.message)
                : null;
          case ApiFailureKind.rateLimited:
            final wait = error.retryAfter ?? const Duration(seconds: 60);
            _error = AuthStrings.retryAfter(wait.inSeconds);
            _startCooldown(wait);
          case ApiFailureKind.network:
            _error = AuthStrings.offline;
          case ApiFailureKind.unauthorized:
            _error = AuthStrings.sessionExpired;
          case ApiFailureKind.notFound:
          case ApiFailureKind.forbidden:
          case ApiFailureKind.server:
          case ApiFailureKind.unknown:
            _error = error.message.isEmpty ? AuthStrings.failed : error.message;
        }
      } else if (error is DomainRejection) {
        _error = error.message;
      } else {
        _error = AuthStrings.failed;
      }
    });
  }

  String? _validPhone() {
    final phone = normalizeSyrianMobile(_phone.text);
    if (phone == null) {
      setState(() => _fieldErrors = {'phone': AuthStrings.phoneInvalid});
    }
    return phone;
  }

  Future<void> _requestCode() async {
    if (_locked) return;
    setState(_clearErrors);
    final phone = _validPhone();
    if (phone == null) return;
    setState(() => _busy = true);
    try {
      final challenge = await ref
          .read(sessionProvider.notifier)
          .requestOtp(phone);
      if (!mounted) return;
      setState(() {
        _challenge = challenge;
        _code.clear();
        // simulation_code is a test-server aid: debug builds only.
        final simulated = challenge.simulationCode;
        if (kDebugMode && simulated != null) _code.text = simulated;
      });
      _startExpiry(challenge.expiresIn);
    } catch (error) {
      _handle(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    final challenge = _challenge;
    if (challenge == null || _locked) return;
    setState(_clearErrors);
    if (_code.text.trim().length != 6) {
      setState(() => _fieldErrors = {'code': AuthStrings.otpLength});
      return;
    }
    if (_expiresLeft == 0) {
      setState(() => _fieldErrors = {'code': AuthStrings.expired});
      return;
    }
    final router = GoRouter.of(context);
    setState(() => _busy = true);
    try {
      final user = await ref
          .read(sessionProvider.notifier)
          .verifyOtp(
            challenge.phone,
            _code.text,
            referralCode: _showReferral ? _referral.text : null,
          );
      _finish(router, user);
    } catch (error) {
      _handle(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _passwordLogin() async {
    if (_locked) return;
    setState(_clearErrors);
    final phone = _validPhone();
    if (phone == null) return;
    if (_password.text.isEmpty) {
      setState(() => _fieldErrors = {'password': AuthStrings.passwordRequired});
      return;
    }
    final router = GoRouter.of(context);
    setState(() => _busy = true);
    try {
      final user = await ref
          .read(sessionProvider.notifier)
          .loginWithPassword(phone, _password.text);
      _finish(router, user);
    } catch (error) {
      _handle(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Google: account picker → ID token → `POST /auth/social/google`.
  Future<void> _googleLogin() async {
    if (_locked) return;
    final google = ref.read(googleIdTokenSourceProvider);
    if (!google.configured) return;
    final router = GoRouter.of(context);
    final session = ref.read(sessionProvider.notifier);
    setState(() {
      _clearErrors();
      _busy = true;
    });
    try {
      final String? idToken;
      try {
        idToken = await google.idToken();
      } on GoogleSignInUnavailable {
        if (mounted) setState(() => _error = AuthStrings.googleFailed);
        return;
      }
      if (idToken == null) return; // cancelled by the buyer
      final user = await session.loginWithGoogle(idToken);
      _finish(router, user);
    } catch (error) {
      if (error is ApiException &&
          error.kind == ApiFailureKind.validation &&
          (error.fieldErrors.containsKey('provider') ||
              error.fieldErrors.containsKey('id_token'))) {
        if (mounted) setState(() => _error = AuthStrings.googleServerOff);
        return;
      }
      _handle(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// After a successful sign-in the session is already `signedIn`. Leave
  /// the login screen for good: replace it with the return path, or pop
  /// back to where it was opened from, or go to Account. Uses the router
  /// captured before the request, so it works even if this screen was
  /// rebuilt meanwhile.
  void _finish(GoRouter router, BuyerUser user) {
    if (mounted) {
      _password.clear();
      _code.clear();
      showToast(context, AuthStrings.welcome(user.name));
    }
    if (widget.fromGate) {
      // Done for the account that just signed in; dropped if it changes.
      unawaited(_pending.runFor(user.id));
      if (router.canPop()) {
        router.pop();
        return;
      }
    } else {
      _pending.drop();
    }
    final next = safeNext(widget.next);
    if (next != null) {
      router.pushReplacement(next);
    } else if (router.canPop()) {
      router.pop();
    } else {
      router.go('/account');
    }
  }

  void _changePhone() {
    _expiryTimer?.cancel();
    setState(() {
      _challenge = null;
      _code.clear();
      _expiresLeft = 0;
      _clearErrors();
    });
  }

  @override
  Widget build(BuildContext context) {
    final sample = ref.watch(authRepositoryProvider).isSample;
    final challenge = _challenge;
    return Scaffold(
      appBar: AppBar(title: const Text(AuthStrings.title)),
      body: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 24),
        children: [
          if (sample) ...[
            const MockBanner(message: ShopStrings.loginMockNote),
            const SizedBox(height: 16),
          ],
          if (challenge == null)
            ..._entry(context)
          else
            ..._otp(context, challenge),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              key: const ValueKey('login-error'),
              textAlign: TextAlign.center,
              style: DooryTypography.label(context)
                  .copyWith(color: DooryColors.danger),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _entry(BuildContext context) {
    final password = _mode == LoginMode.password;
    return [
      Text(
        AuthStrings.heading,
        textAlign: TextAlign.center,
        style: DooryTypography.page(context),
      ),
      const SizedBox(height: 6),
      Text(
        AuthStrings.subheading,
        textAlign: TextAlign.center,
        style: DooryTypography.label(context),
      ),
      const SizedBox(height: 20),
      _ModeTabs(
        mode: _mode,
        onChanged: (mode) => setState(() {
          _mode = mode;
          _clearErrors();
        }),
      ),
      const SizedBox(height: 20),
      _PhoneField(
        controller: _phone,
        error: _fieldErrors['phone'],
        onSubmitted: password ? null : (_) => _requestCode(),
      ),
      if (password) ...[
        const SizedBox(height: 14),
        Text(AuthStrings.password, style: DooryTypography.labelStrong(context)),
        const SizedBox(height: 6),
        TextField(
          key: const ValueKey('login-password'),
          controller: _password,
          obscureText: _obscure,
          enableSuggestions: false,
          autocorrect: false,
          textDirection: TextDirection.ltr,
          keyboardType: TextInputType.visiblePassword,
          onSubmitted: (_) => _passwordLogin(),
          decoration: InputDecoration(
            hintText: AuthStrings.passwordHint,
            errorText: _fieldErrors['password'],
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: _obscure
                  ? AuthStrings.showPassword
                  : AuthStrings.hidePassword,
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          AuthStrings.passwordNote,
          style: DooryTypography.cardMeta(context),
        ),
      ],
      const SizedBox(height: 20),
      _SubmitButton(
        key: const ValueKey('login-submit'),
        label: password ? AuthStrings.signIn : AuthStrings.sendCode,
        busy: _busy,
        cooldown: _cooldown,
        onPressed: password ? _passwordLogin : _requestCode,
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          const Expanded(child: Divider(color: DooryColors.border)),
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
            child: Text(AuthStrings.or, style: DooryTypography.label(context)),
          ),
          const Expanded(child: Divider(color: DooryColors.border)),
        ],
      ),
      const SizedBox(height: 16),
      // BACKEND: AVAILABLE POST /auth/social/google {id_token}. The button
      // needs GOOGLE_SERVER_CLIENT_ID (see BACKEND_HOOKS.md); without it it
      // shows «غير مفعّل».
      _GoogleButton(
        key: const ValueKey('login-social-google'),
        configured: ref.watch(googleIdTokenSourceProvider).configured,
        busy: _busy,
        onPressed: _locked ? null : _googleLogin,
      ),
      const SizedBox(height: 10),
      // BACKEND: AVAILABLE POST /auth/social/apple; the app has no Apple
      // sign-in (low priority), so it stays «غير مدعوم».
      const _SocialButton(
        key: ValueKey('login-social-apple'),
        label: AuthStrings.apple,
        icon: Icons.apple,
      ),
      const SizedBox(height: 20),
      Text(
        AuthStrings.terms,
        textAlign: TextAlign.center,
        style: DooryTypography.cardMeta(context),
      ),
    ];
  }

  List<Widget> _otp(BuildContext context, OtpChallenge challenge) {
    final simulated = kDebugMode ? challenge.simulationCode : null;
    final expired = _expiresLeft == 0;
    return [
      Text(
        AuthStrings.otpTitle,
        key: const ValueKey('otp-step'),
        textAlign: TextAlign.center,
        style: DooryTypography.page(context),
      ),
      const SizedBox(height: 6),
      Text(
        AuthStrings.otpBody(formatPhone(challenge.phone)),
        textAlign: TextAlign.center,
        style: DooryTypography.label(context),
      ),
      const SizedBox(height: 6),
      Text(
        AuthStrings.whatsappMissing,
        key: const ValueKey('otp-whatsapp-missing'),
        textAlign: TextAlign.center,
        style: DooryTypography.cardMeta(
          context,
          color: DooryColors.backendMissing,
        ),
      ),
      const SizedBox(height: 20),
      _OtpBoxes(
        controller: _code,
        error: _fieldErrors['code'],
        onCompleted: _verify,
      ),
      if (simulated != null) ...[
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const DemoLabel(),
            const SizedBox(width: 8),
            Text(
              AuthStrings.debugCode,
              key: const ValueKey('otp-debug-code'),
              style: DooryTypography.cardMeta(context),
            ),
          ],
        ),
      ],
      const SizedBox(height: 12),
      Text(
        expired
            ? AuthStrings.expired
            : AuthStrings.expiresIn(AuthStrings.clock(_expiresLeft)),
        key: const ValueKey('otp-countdown'),
        textAlign: TextAlign.center,
        style: DooryTypography.label(context)
            .copyWith(color: expired ? DooryColors.danger : null),
      ),
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton(
            key: const ValueKey('otp-resend'),
            onPressed: !expired || _locked ? null : _requestCode,
            child: Text(
              expired
                  ? AuthStrings.resend
                  : AuthStrings.resendIn(AuthStrings.clock(_expiresLeft)),
            ),
          ),
          TextButton(
            key: const ValueKey('otp-change-phone'),
            onPressed: _busy ? null : _changePhone,
            child: const Text(AuthStrings.changePhone),
          ),
        ],
      ),
      if (!_showReferral)
        TextButton(
          key: const ValueKey('otp-referral-toggle'),
          onPressed: () => setState(() => _showReferral = true),
          child: const Text(AuthStrings.referralToggle),
        )
      else ...[
        const SizedBox(height: 4),
        TextField(
          key: const ValueKey('otp-referral'),
          controller: _referral,
          maxLength: 16,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: AuthStrings.referral,
            errorText: _fieldErrors['referral_code'],
            border: const OutlineInputBorder(),
          ),
        ),
      ],
      const SizedBox(height: 12),
      _SubmitButton(
        key: const ValueKey('otp-verify'),
        label: AuthStrings.verify,
        busy: _busy,
        cooldown: _cooldown,
        onPressed: _verify,
      ),
    ];
  }
}

class _ModeTabs extends StatelessWidget {
  const _ModeTabs({required this.mode, required this.onChanged});

  final LoginMode mode;
  final ValueChanged<LoginMode> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(LoginMode value, String label, String key) {
      final selected = value == mode;
      return Expanded(
        child: InkWell(
          key: ValueKey(key),
          onTap: () => onChanged(value),
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? DooryColors.primary : DooryColors.border,
                  width: selected ? 2 : 1,
                ),
              ),
            ),
            child: Text(
              label,
              style: DooryTypography.labelStrong(context).copyWith(
                color: selected
                    ? DooryColors.primary
                    : DooryColors.textSecondary,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tab(LoginMode.otp, AuthStrings.modeOtp, 'login-mode-otp'),
        tab(
          LoginMode.password,
          AuthStrings.modePassword,
          'login-mode-password',
        ),
      ],
    );
  }
}

/// Fixed «+963» box and the national number, left-to-right.
class _PhoneField extends StatelessWidget {
  const _PhoneField({
    required this.controller,
    required this.error,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String? error;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(AuthStrings.phone, style: DooryTypography.labelStrong(context)),
        const SizedBox(height: 6),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            key: const ValueKey('login-phone'),
            controller: controller,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumberNational],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ],
            onSubmitted: onSubmitted,
            decoration: InputDecoration(
              hintText: AuthStrings.phoneHint,
              errorText: error,
              border: const OutlineInputBorder(),
              prefixIcon: Container(
                key: const ValueKey('login-phone-prefix'),
                width: 64,
                alignment: Alignment.center,
                margin: const EdgeInsetsDirectional.only(end: 8),
                decoration: const BoxDecoration(
                  border: BorderDirectional(
                    end: BorderSide(color: DooryColors.border),
                  ),
                ),
                child: Text(
                  AuthStrings.phonePrefix,
                  style: DooryTypography.labelStrong(context),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Six boxes over one invisible field (paste and autofill keep working).
class _OtpBoxes extends StatelessWidget {
  const _OtpBoxes({
    required this.controller,
    required this.error,
    required this.onCompleted,
  });

  final TextEditingController controller;
  final String? error;
  final VoidCallback onCompleted;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (context, value, _) => Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 6; i++)
                      Container(
                        key: ValueKey('otp-box-$i'),
                        width: 44,
                        height: 52,
                        margin: const EdgeInsetsDirectional.symmetric(
                          horizontal: 4,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: error != null
                                ? DooryColors.danger
                                : i == value.text.length
                                ? DooryColors.primary
                                : DooryColors.borderControl,
                            width: i == value.text.length ? 2 : 1,
                          ),
                        ),
                        child: Text(
                          i < value.text.length ? value.text[i] : '',
                          style: DooryTypography.page(context),
                        ),
                      ),
                  ],
                ),
              ),
              Positioned.fill(
                child: Opacity(
                  opacity: 0,
                  child: TextField(
                    key: const ValueKey('otp-code'),
                    controller: controller,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    showCursor: false,
                    enableInteractiveSelection: false,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    onChanged: (text) {
                      if (text.length == 6) onCompleted();
                    },
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      counterText: '',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(
            error!,
            key: const ValueKey('otp-code-error'),
            style: DooryTypography.label(context)
                .copyWith(color: DooryColors.danger),
          ),
        ],
      ],
    );
  }
}

class _SubmitButton extends StatelessWidget {
  const _SubmitButton({
    required this.label,
    required this.busy,
    required this.cooldown,
    required this.onPressed,
    super.key,
  });

  final String label;
  final bool busy;
  final int cooldown;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        DooryPrimaryButton(
          label: cooldown > 0 ? '$label ($cooldown)' : label,
          busy: busy,
          onPressed: busy || cooldown > 0 ? null : onPressed,
        ),
        if (cooldown > 0) ...[
          const SizedBox(height: 6),
          Text(
            AuthStrings.retryAfter(cooldown),
            key: const ValueKey('login-retry-after'),
            style: DooryTypography.cardMeta(context, color: DooryColors.danger),
          ),
        ],
      ],
    );
  }
}

/// Google / Apple: shown, disabled, with a red «غير مدعوم».
class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.label, required this.icon, super.key});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton(
        onPressed: null,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: DooryColors.textSecondary),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DooryTypography.label(context),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              AuthStrings.unsupported,
              style: DooryTypography.cardMeta(
                context,
                color: DooryColors.backendMissing,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Google: enabled when the client IDs are configured; otherwise disabled
/// with a red «غير مفعّل».
class _GoogleButton extends StatelessWidget {
  const _GoogleButton({
    required this.configured,
    required this.busy,
    required this.onPressed,
    super.key,
  });

  final bool configured;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton(
        onPressed: configured && !busy ? onPressed : null,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.g_mobiledata,
              size: 26,
              color: configured
                  ? DooryColors.textPrimary
                  : DooryColors.textSecondary,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                AuthStrings.google,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DooryTypography.label(context),
              ),
            ),
            if (!configured) ...[
              const SizedBox(width: 8),
              Text(
                AuthStrings.notEnabled,
                key: const ValueKey('login-google-not-enabled'),
                style: DooryTypography.cardMeta(
                  context,
                  color: DooryColors.backendMissing,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
