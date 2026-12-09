import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/auth_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/commerce_models.dart';
import '../auth/session_controller.dart';
import 'auth_form_state.dart';

/// Phone change: a code to the current phone (`phone_change_old`), a code to
/// the new phone (`phone_change_new`), then both together.
///
/// Phones, codes and responses are never logged.
// BACKEND: AVAILABLE POST /me/phone-change/request-old, /request-new {phone},
// /complete {new_phone, old_code, new_code}
// BACKEND: MISSING OTP delivery over WhatsApp (codes are not sent yet)
class PhoneChangeScreen extends ConsumerStatefulWidget {
  const PhoneChangeScreen({super.key});

  @override
  ConsumerState<PhoneChangeScreen> createState() => _PhoneChangeScreenState();
}

enum _Step { old, fresh, complete }

class _PhoneChangeScreenState extends ConsumerState<PhoneChangeScreen>
    with AuthFormState {
  final _oldCode = TextEditingController();
  final _newPhone = TextEditingController();
  final _newCode = TextEditingController();
  OtpChallenge? _oldChallenge;
  OtpChallenge? _newChallenge;
  _Step? _busy;

  @override
  void dispose() {
    _oldCode.dispose();
    _newPhone.dispose();
    _newCode.dispose();
    super.dispose();
  }

  bool get _locked => _busy != null || coolingDown;

  Future<void> _run(_Step step, Future<void> Function() action) async {
    if (_locked) return;
    setState(() {
      clearErrors();
      _busy = step;
    });
    try {
      await action();
    } catch (error) {
      handleAuthError(error, rename: const {'new_phone': 'phone'});
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _fill(TextEditingController controller, OtpChallenge challenge) {
    // Test-server aid: debug builds only.
    final simulated = challenge.simulationCode;
    if (kDebugMode && simulated != null) controller.text = simulated;
  }

  Future<void> _requestOld() => _run(_Step.old, () async {
    final challenge = await ref
        .read(sessionProvider.notifier)
        .requestPhoneChangeOld();
    if (!mounted) return;
    setState(() => _oldChallenge = challenge);
    _fill(_oldCode, challenge);
  });

  Future<void> _requestNew() async {
    final phone = normalizeSyrianMobile(_newPhone.text);
    if (phone == null) {
      setState(() {
        clearErrors();
        fieldErrors = {'phone': AuthStrings.phoneInvalid};
      });
      return;
    }
    if (phone == ref.read(sessionProvider).user?.phone) {
      setState(() {
        clearErrors();
        fieldErrors = {'phone': AuthStrings.samePhone};
      });
      return;
    }
    await _run(_Step.fresh, () async {
      final challenge = await ref
          .read(sessionProvider.notifier)
          .requestPhoneChangeNew(phone);
      if (!mounted) return;
      setState(() => _newChallenge = challenge);
      _fill(_newCode, challenge);
    });
  }

  Future<void> _complete() async {
    final fresh = _newChallenge;
    if (_oldChallenge == null || fresh == null) return;
    final errors = <String, String>{
      if (_oldCode.text.trim().length != 6) 'old_code': AuthStrings.otpLength,
      if (_newCode.text.trim().length != 6) 'new_code': AuthStrings.otpLength,
    };
    if (errors.isNotEmpty) {
      setState(() {
        clearErrors();
        fieldErrors = errors;
      });
      return;
    }
    final router = GoRouter.of(context);
    await _run(_Step.complete, () async {
      await ref
          .read(sessionProvider.notifier)
          .completePhoneChange(fresh.phone, _oldCode.text, _newCode.text);
      if (mounted) showToast(context, AuthStrings.phoneChanged);
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/profile');
      }
    });
  }

  Widget _codeField(String key, TextEditingController controller) {
    return TextField(
      key: ValueKey(key),
      controller: controller,
      keyboardType: TextInputType.number,
      textDirection: TextDirection.ltr,
      autofillHints: const [AutofillHints.oneTimeCode],
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(6),
      ],
      decoration: InputDecoration(
        labelText: AuthStrings.otpCodeLabel,
        errorText: fieldErrors[key],
        border: const OutlineInputBorder(),
      ),
    );
  }

  String _label(String label) => coolingDown ? '$label ($cooldown)' : label;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).user;
    final serverCode = fieldErrors['code'];
    return Scaffold(
      appBar: AppBar(title: const Text(AuthStrings.phoneChangeTitle)),
      body: ListView(
        padding: const EdgeInsetsDirectional.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 0),
            child: Text(
              AuthStrings.whatsappMissing,
              key: const ValueKey('phone-change-whatsapp-missing'),
              style: DooryTypography.cardMeta(
                context,
                color: DooryColors.backendMissing,
              ),
            ),
          ),
          SectionCard(
            title: AuthStrings.phoneChangeStep1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AuthStrings.otpBody(formatPhone(user?.phone ?? '')),
                  style: DooryTypography.label(context),
                ),
                const SizedBox(height: 12),
                if (_oldChallenge != null) ...[
                  _codeField('old_code', _oldCode),
                  const SizedBox(height: 12),
                ],
                DooryOutlineButton(
                  key: const ValueKey('phone-change-request-old'),
                  label: _label(
                    _oldChallenge == null
                        ? AuthStrings.sendCode
                        : AuthStrings.resend,
                  ),
                  onPressed: _locked ? null : _requestOld,
                ),
              ],
            ),
          ),
          SectionCard(
            title: AuthStrings.phoneChangeStep2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthTextField(
                  key: const ValueKey('phone-change-new-phone'),
                  label: AuthStrings.newPhone,
                  hint: AuthStrings.phoneHint,
                  controller: _newPhone,
                  error: fieldErrors['phone'],
                  keyboardType: TextInputType.phone,
                  ltr: true,
                ),
                const SizedBox(height: 12),
                if (_newChallenge != null) ...[
                  _codeField('new_code', _newCode),
                  const SizedBox(height: 12),
                ],
                DooryOutlineButton(
                  key: const ValueKey('phone-change-request-new'),
                  label: _label(
                    _newChallenge == null
                        ? AuthStrings.sendCode
                        : AuthStrings.resend,
                  ),
                  onPressed: _locked ? null : _requestNew,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
            child: DooryPrimaryButton(
              key: const ValueKey('phone-change-complete'),
              label: _label(AuthStrings.phoneChangeSubmit),
              busy: _busy == _Step.complete,
              onPressed:
                  _locked || _oldChallenge == null || _newChallenge == null
                  ? null
                  : _complete,
            ),
          ),
          if (serverCode != null || formError != null)
            Padding(
              padding: const EdgeInsetsDirectional.all(16),
              child: Text(
                serverCode ?? formError!,
                key: const ValueKey('phone-change-error'),
                style: DooryTypography.label(context)
                    .copyWith(color: DooryColors.danger),
              ),
            ),
        ],
      ),
    );
  }
}
