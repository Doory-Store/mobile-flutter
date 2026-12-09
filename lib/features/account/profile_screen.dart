import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/auth_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/commerce_models.dart';
import '../auth/session_controller.dart';
import 'auth_form_state.dart';

/// Account settings (signed-in only; the router sends guests to login).
///
/// Name (`PATCH /me`), email and password (`PATCH /me/credentials`), phone
/// change, active sessions, referral code, account deletion and logout.
/// 422 errors show under their field; a 429 disables the buttons for
/// `Retry-After` seconds.
// BACKEND: AVAILABLE PATCH /me, PATCH /me/credentials, GET /me/sessions,
// /me/phone-change/*, GET /referrals/me, POST /me/data-requests {deletion}
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

enum _Section { name, email, password, delete }

class _ProfileScreenState extends ConsumerState<ProfileScreen>
    with AuthFormState {
  late final TextEditingController _name;
  late final TextEditingController _email;
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  _Section? _busy;
  _Section? _errorAt;
  late final Future<ReferralInfo?> _referral;

  @override
  void initState() {
    super.initState();
    final user = ref.read(sessionProvider).user;
    _name = TextEditingController(text: user?.name);
    _email = TextEditingController(text: user?.realEmail);
    _referral = _loadReferral();
  }

  /// `GET /referrals/me`; the row is simply hidden when it fails.
  Future<ReferralInfo?> _loadReferral() async {
    try {
      final info = await ref.read(sessionProvider.notifier).referral();
      return info.code.isEmpty ? null : info;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _locked => _busy != null || coolingDown;

  Future<void> _run(_Section section, Future<void> Function() action) async {
    if (_locked) return;
    setState(() {
      clearErrors();
      _errorAt = section;
      _busy = section;
    });
    try {
      await action();
    } catch (error) {
      handleAuthError(error);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _local(_Section section, Map<String, String> errors) {
    setState(() {
      clearErrors();
      _errorAt = section;
      fieldErrors = errors;
    });
  }

  Future<void> _saveName() async {
    final name = _name.text.trim();
    if (name.length < 2 || name.length > 120) {
      _local(_Section.name, {'name': ShopStrings.nameInvalid});
      return;
    }
    await _run(_Section.name, () async {
      await ref.read(sessionProvider.notifier).updateName(name);
      if (mounted) showToast(context, ShopStrings.profileSaved);
    });
  }

  Future<void> _saveEmail() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email) ||
        email.length > 255) {
      _local(_Section.email, {'email': AuthStrings.emailInvalid});
      return;
    }
    await _run(_Section.email, () async {
      await ref.read(sessionProvider.notifier).updateCredentials(email: email);
      if (mounted) showToast(context, AuthStrings.emailSaved);
    });
  }

  Future<void> _savePassword() async {
    final password = _password.text;
    if (password.length < 8 || password.length > 128) {
      _local(_Section.password, {'password': AuthStrings.passwordLength});
      return;
    }
    if (_confirm.text != password) {
      _local(_Section.password, {'password_confirm': AuthStrings.mismatch});
      return;
    }
    await _run(_Section.password, () async {
      await ref
          .read(sessionProvider.notifier)
          .updateCredentials(password: password);
      _password.clear();
      _confirm.clear();
      if (mounted) showToast(context, AuthStrings.passwordSaved);
    });
  }

  Future<void> _deleteAccount() async {
    final ok = await confirmAction(
      context,
      title: AuthStrings.deleteTitle,
      body: AuthStrings.deleteBody,
      confirmLabel: AuthStrings.deleteConfirm,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    await _run(_Section.delete, () async {
      await ref.read(sessionProvider.notifier).requestAccountDeletion();
      messenger?.showSnackBar(
        const SnackBar(content: Text(AuthStrings.deleteRequested)),
      );
      router.go('/account');
    });
  }

  Future<void> _logout() async {
    final ok = await confirmAction(
      context,
      title: ShopStrings.logoutConfirm,
      confirmLabel: ShopStrings.logout,
    );
    if (!ok || !mounted) return;
    final router = GoRouter.of(context);
    // POST /auth/logout; the token is cleared even if it fails.
    await ref.read(sessionProvider.notifier).signOut();
    router.go('/account');
  }

  Widget? _errorFor(_Section section) {
    final message = formError;
    if (message == null || _errorAt != section) return null;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 8),
      child: Text(
        message,
        key: ValueKey('profile-error-${section.name}'),
        style: DooryTypography.label(context)
            .copyWith(color: DooryColors.danger),
      ),
    );
  }

  String _label(String label) => coolingDown ? '$label ($cooldown)' : label;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final user = session.user;
    final deletable = ref
        .read(sessionProvider.notifier)
        .supportsAccountDeletion;
    return Scaffold(
      appBar: AppBar(title: const Text(AuthStrings.settingsTitle)),
      body: ListView(
        padding: const EdgeInsetsDirectional.only(bottom: 24),
        children: [
          if (session.sample) ...[
            const MockBanner(),
            const SizedBox(height: 12),
          ],
          SectionCard(
            title: AuthStrings.personalInfo,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthTextField(
                  key: const ValueKey('profile-name'),
                  label: ShopStrings.fullName,
                  controller: _name,
                  error: fieldErrors['name'],
                ),
                const SizedBox(height: 12),
                DooryPrimaryButton(
                  key: const ValueKey('profile-name-save'),
                  label: _label(ShopStrings.save),
                  busy: _busy == _Section.name,
                  onPressed: _locked ? null : _saveName,
                ),
                ?_errorFor(_Section.name),
                const SizedBox(height: 16),
                InfoRow(
                  label: ShopStrings.phone,
                  value: user == null || user.phone.isEmpty
                      ? AuthStrings.noPhone
                      : formatPhone(user.phone),
                  strong: true,
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: user == null || user.phone.isEmpty
                      // BACKEND: MISSING adding a first phone to a Google
                      // account (phone change needs the current phone).
                      ? Text(
                          AuthStrings.addPhoneMissing,
                          key: const ValueKey('profile-add-phone-missing'),
                          style: DooryTypography.cardMeta(
                            context,
                            color: DooryColors.backendMissing,
                          ),
                        )
                      : TextButton(
                          key: const ValueKey('profile-change-phone'),
                          onPressed: () => context.push('/profile/phone'),
                          child: const Text(ShopStrings.changePhoneNumber),
                        ),
                ),
              ],
            ),
          ),
          SectionCard(
            title: AuthStrings.email,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthTextField(
                  key: const ValueKey('credentials-email'),
                  label: AuthStrings.email,
                  controller: _email,
                  error: fieldErrors['email'],
                  keyboardType: TextInputType.emailAddress,
                  ltr: true,
                ),
                const SizedBox(height: 12),
                DooryPrimaryButton(
                  key: const ValueKey('credentials-email-save'),
                  label: _label(AuthStrings.saveEmail),
                  busy: _busy == _Section.email,
                  onPressed: _locked ? null : _saveEmail,
                ),
                ?_errorFor(_Section.email),
              ],
            ),
          ),
          SectionCard(
            title: AuthStrings.passwordSection,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AuthStrings.passwordSectionNote,
                  style: DooryTypography.cardMeta(context),
                ),
                const SizedBox(height: 12),
                AuthTextField(
                  key: const ValueKey('credentials-password'),
                  label: AuthStrings.newPassword,
                  hint: AuthStrings.passwordHint,
                  controller: _password,
                  error: fieldErrors['password'],
                  obscure: _obscure,
                  ltr: true,
                  keyboardType: TextInputType.visiblePassword,
                  onToggleObscure: () => setState(() => _obscure = !_obscure),
                ),
                const SizedBox(height: 12),
                AuthTextField(
                  key: const ValueKey('credentials-confirm'),
                  label: AuthStrings.confirmPassword,
                  controller: _confirm,
                  error: fieldErrors['password_confirm'],
                  obscure: _obscure,
                  ltr: true,
                  keyboardType: TextInputType.visiblePassword,
                ),
                const SizedBox(height: 12),
                DooryPrimaryButton(
                  key: const ValueKey('credentials-password-save'),
                  label: _label(AuthStrings.savePassword),
                  busy: _busy == _Section.password,
                  onPressed: _locked ? null : _savePassword,
                ),
                ?_errorFor(_Section.password),
              ],
            ),
          ),
          SectionCard(
            title: ShopStrings.security,
            padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 4),
            child: Column(
              children: [
                ListTile(
                  key: const ValueKey('profile-sessions'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.devices_outlined),
                  title: const Text(ShopStrings.sessions),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => context.push('/sessions'),
                ),
                FutureBuilder<ReferralInfo?>(
                  future: _referral,
                  builder: (context, snapshot) {
                    final info = snapshot.data;
                    if (info == null) return const SizedBox.shrink();
                    return ListTile(
                      key: const ValueKey('profile-referral'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.card_giftcard_outlined),
                      title: const Text(AuthStrings.myReferral),
                      subtitle: Text(
                        AuthStrings.referralUsed(info.redeemed, info.max),
                      ),
                      trailing: TextButton.icon(
                        key: const ValueKey('profile-referral-code'),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: info.code),
                          );
                          if (context.mounted) {
                            showToast(context, AuthStrings.copied);
                          }
                        },
                        icon: const Icon(Icons.copy, size: 18),
                        label: Text(
                          info.code,
                          textDirection: TextDirection.ltr,
                        ),
                      ),
                    );
                  },
                ),
                // BACKEND: AVAILABLE POST /me/data-requests {type: export},
                // but the result is a server file path with no download URL.
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.download_outlined),
                  title: const Text(ShopStrings.requestMyData),
                  onTap: () => showNotWired(
                    context,
                    feature: ShopStrings.dataRequestFeature,
                  ),
                ),
                ListTile(
                  key: const ValueKey('profile-delete'),
                  contentPadding: EdgeInsets.zero,
                  enabled: deletable && !_locked,
                  leading: const Icon(
                    Icons.delete_forever_outlined,
                    color: DooryColors.danger,
                  ),
                  title: Text(
                    ShopStrings.deleteAccount,
                    style: DooryTypography.body(context)
                        .copyWith(color: DooryColors.danger),
                  ),
                  trailing: deletable
                      ? (_busy == _Section.delete
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : null)
                      : Text(
                          AuthStrings.unsupported,
                          key: const ValueKey('profile-delete-unsupported'),
                          style: DooryTypography.cardMeta(
                            context,
                            color: DooryColors.backendMissing,
                          ),
                        ),
                  onTap: deletable ? _deleteAccount : null,
                ),
                ?_errorFor(_Section.delete),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
            child: DooryOutlineButton(
              key: const ValueKey('profile-logout'),
              label: ShopStrings.logout,
              icon: Icons.logout,
              onPressed: _logout,
            ),
          ),
        ],
      ),
    );
  }
}
