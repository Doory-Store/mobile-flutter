import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/auth_strings.dart';
import '../../core/network/api_exception.dart';
import '../../data/repositories/commerce/commerce_contracts.dart';

/// Shared error handling for the account forms, same rules as login:
/// 422 → messages under their field ([fieldErrors]); 429 → [cooldown]
/// seconds with the buttons disabled (`Retry-After`); anything else →
/// [formError]. Nothing is logged.
mixin AuthFormState<T extends StatefulWidget> on State<T> {
  Map<String, String> fieldErrors = const {};
  String? formError;
  int cooldown = 0;
  Timer? _cooldownTimer;

  bool get coolingDown => cooldown > 0;

  void clearErrors() {
    fieldErrors = const {};
    formError = null;
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }

  void _startCooldown(Duration wait) {
    _cooldownTimer?.cancel();
    cooldown = wait.inSeconds <= 0 ? 1 : wait.inSeconds;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => cooldown = cooldown > 0 ? cooldown - 1 : 0);
      if (cooldown == 0) timer.cancel();
    });
  }

  /// Maps [error] into the form. [rename] maps server field names to the
  /// form's (e.g. `code` → `old_code`).
  void handleAuthError(Object error, {Map<String, String> rename = const {}}) {
    if (!mounted) return;
    setState(() {
      clearErrors();
      if (error is ApiException) {
        switch (error.kind) {
          case ApiFailureKind.validation:
            fieldErrors = {
              for (final entry in error.fieldErrors.entries)
                rename[entry.key] ?? entry.key: entry.value,
            };
            if (fieldErrors.isEmpty) {
              formError = error.message.isEmpty
                  ? AuthStrings.failed
                  : error.message;
            }
          case ApiFailureKind.rateLimited:
            final wait = error.retryAfter ?? const Duration(seconds: 60);
            formError = AuthStrings.retryAfter(wait.inSeconds);
            _startCooldown(wait);
          case ApiFailureKind.network:
            formError = AuthStrings.offline;
          case ApiFailureKind.unauthorized:
            formError = AuthStrings.sessionExpired;
          case ApiFailureKind.notFound:
          case ApiFailureKind.forbidden:
          case ApiFailureKind.server:
          case ApiFailureKind.unknown:
            formError = error.message.isEmpty
                ? AuthStrings.failed
                : error.message;
        }
      } else if (error is DomainRejection) {
        formError = error.message;
      } else {
        formError = AuthStrings.failed;
      }
    });
  }
}

/// A labelled text field with an inline (422) error.
class AuthTextField extends StatelessWidget {
  const AuthTextField({
    required this.label,
    required this.controller,
    this.error,
    this.hint,
    this.obscure = false,
    this.keyboardType,
    this.ltr = false,
    this.onToggleObscure,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final String? error;
  final String? hint;
  final bool obscure;
  final TextInputType? keyboardType;
  final bool ltr;
  final VoidCallback? onToggleObscure;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      enableSuggestions: !obscure,
      autocorrect: false,
      keyboardType: keyboardType,
      textDirection: ltr ? TextDirection.ltr : null,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: error,
        errorMaxLines: 3,
        border: const OutlineInputBorder(),
        suffixIcon: onToggleObscure == null
            ? null
            : IconButton(
                tooltip: obscure
                    ? AuthStrings.showPassword
                    : AuthStrings.hidePassword,
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: onToggleObscure,
              ),
      ),
    );
  }
}
