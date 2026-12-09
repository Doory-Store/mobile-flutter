import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/checkout_strings.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/account/account_scope.dart';
import '../auth/session_controller.dart';

/// Guest checkout phone check (Decision 1): `POST /auth/otp {purpose:
/// checkout}` then `/auth/otp/verify`; the session is stored like a login.
/// Resolves to true once signed in; false for «تعديل الرقم» or a close.
// BACKEND: AVAILABLE POST /auth/otp, /auth/otp/verify (purpose checkout).
// BACKEND: MISSING a guest order without OTP.
Future<bool> showCheckoutOtpSheet(BuildContext context, String phone) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _CheckoutOtpSheet(phone: phone),
  );
  return ok ?? false;
}

class _CheckoutOtpSheet extends ConsumerStatefulWidget {
  const _CheckoutOtpSheet({required this.phone});

  final String phone;

  @override
  ConsumerState<_CheckoutOtpSheet> createState() => _CheckoutOtpSheetState();
}

class _CheckoutOtpSheetState extends ConsumerState<_CheckoutOtpSheet> {
  final _code = TextEditingController();
  Timer? _timer;
  int _wait = 0;
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_send);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startWait(int seconds) {
    _timer?.cancel();
    setState(() => _wait = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _wait = _wait > 0 ? _wait - 1 : 0);
      if (_wait == 0) timer.cancel();
    });
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final challenge = await ref
          .read(sessionProvider.notifier)
          .requestOtp(widget.phone, purpose: 'checkout');
      if (!mounted) return;
      _code.clear();
      // simulation_code is a test-server aid: debug builds only.
      final simulated = challenge.simulationCode;
      if (kDebugMode && simulated != null) _code.text = simulated;
      setState(() {
        _busy = false;
        _sent = true;
      });
      _startWait(59);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _message(error);
      });
    }
  }

  String _message(Object error) {
    if (error is ApiException) {
      if (error.kind == ApiFailureKind.rateLimited) {
        return CheckoutStrings.tooMany;
      }
      if (error.kind == ApiFailureKind.validation) {
        return error.fieldErrors['code'] != null
            ? CheckoutStrings.wrongCode
            : error.fieldErrors['phone'] ?? error.message;
      }
    }
    return accountErrorMessage(error);
  }

  Future<void> _verify() async {
    if (_busy || _code.text.length != 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .verifyOtp(widget.phone, _code.text, purpose: 'checkout');
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _message(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final minutes = _wait ~/ 60;
    final seconds = (_wait % 60).toString().padLeft(2, '0');
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        key: const ValueKey('checkout-otp'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            CheckoutStrings.otpTitle,
            style: DooryTypography.section(context),
          ),
          const SizedBox(height: 6),
          Text(
            CheckoutStrings.otpBody,
            style: DooryTypography.body(context)
                .copyWith(fontSize: 13, color: DooryColors.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            formatPhone(widget.phone),
            style: DooryTypography.labelStrong(context),
          ),
          const SizedBox(height: 16),
          _CodeBoxes(
            controller: _code,
            error: _error != null,
            onCompleted: _verify,
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 6),
              child: Text(
                _error!,
                key: const ValueKey('checkout-otp-error'),
                textAlign: TextAlign.center,
                style: DooryTypography.label(context)
                    .copyWith(color: DooryColors.danger),
              ),
            ),
          const SizedBox(height: 12),
          DooryPrimaryButton(
            key: const ValueKey('checkout-otp-verify'),
            label: CheckoutStrings.verify,
            busy: _busy,
            onPressed: _sent ? _verify : null,
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text(CheckoutStrings.editNumber),
                ),
              ),
              Flexible(
                child: TextButton(
                  key: const ValueKey('checkout-otp-resend'),
                  onPressed: _wait > 0 || _busy ? null : _send,
                  child: Text(
                    _wait > 0
                        ? CheckoutStrings.resendIn('$minutes:$seconds')
                        : CheckoutStrings.resend,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Six 44 × 52 boxes over one hidden field (LTR, SMS autofill).
class _CodeBoxes extends StatelessWidget {
  const _CodeBoxes({
    required this.controller,
    required this.error,
    required this.onCompleted,
  });

  final TextEditingController controller;
  final bool error;
  final VoidCallback onCompleted;

  @override
  Widget build(BuildContext context) {
    return Directionality(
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
                    width: 44,
                    height: 52,
                    margin: const EdgeInsetsDirectional.symmetric(
                      horizontal: 4,
                    ),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: error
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
                key: const ValueKey('checkout-otp-code'),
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
    );
  }
}
