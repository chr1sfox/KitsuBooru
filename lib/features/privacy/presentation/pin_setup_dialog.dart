import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/security/app_lock_service.dart';
import '../../../l10n/generated/app_localizations.dart';

Future<String?> showPinSetupDialog(
  BuildContext context, {
  bool isChanging = false,
  bool showLossWarning = true,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _PinDialog(
        isChanging: isChanging,
        showLossWarning: showLossWarning,
      ),
    );

Future<bool> showPinVerifyDialog(
  BuildContext context, {
  required Future<bool> Function(String) verifyPin,
  Future<PinVerificationResult> Function(String)? verifyPinAttempt,
  Future<bool> Function()? verifyBiometric,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _PinDialog(
        verifyPin: verifyPin,
        verifyPinAttempt: verifyPinAttempt,
        verifyBiometric: verifyBiometric,
      ),
    ) ??
    false;

class _PinDialog extends StatefulWidget {
  const _PinDialog({
    this.isChanging = false,
    this.showLossWarning = false,
    this.verifyPin,
    this.verifyPinAttempt,
    this.verifyBiometric,
  });

  final bool isChanging;
  final bool showLossWarning;
  final Future<bool> Function(String)? verifyPin;
  final Future<PinVerificationResult> Function(String)? verifyPinAttempt;
  final Future<bool> Function()? verifyBiometric;

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final input = TextEditingController();
  String? first;
  String? error;
  bool busy = false;
  bool obscure = true;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> verifyWithBiometrics() async {
    final biometric = widget.verifyBiometric;
    if (biometric == null || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    final ok = await biometric();
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
      return;
    }
    setState(() => busy = false);
  }

  String _formatLockout(AppLocalizations l, PinLockoutStatus lockout) {
    final seconds = (lockout.remaining.inMilliseconds + 999) ~/ 1000;
    if (seconds >= 60) {
      return l.privacyLockoutMinutesMessage(seconds ~/ 60, seconds % 60);
    }
    return l.privacyLockoutMessage(seconds);
  }

  Future<void> submit() async {
    final l = AppLocalizations.of(context);
    final pin = input.text.trim();
    if (!AppLockService.isValidPinFormat(pin) || busy) {
      setState(() => error = l.privacyPinFormatHint);
      return;
    }
    if (widget.verifyPinAttempt != null || widget.verifyPin != null) {
      setState(() => busy = true);
      if (widget.verifyPinAttempt != null) {
        final result = await widget.verifyPinAttempt!(pin);
        if (!mounted) return;
        if (result.isVerified) {
          Navigator.pop(context, true);
          return;
        }
        setState(() {
          busy = false;
          error = result.status == PinVerificationStatus.lockedOut
              ? _formatLockout(l, result.lockout)
              : l.privacyWrongPinError;
          input.clear();
        });
        return;
      }
      final ok = await widget.verifyPin!(pin);
      if (!mounted) return;
      if (ok) {
        Navigator.pop(context, true);
        return;
      }
      setState(() {
        busy = false;
        error = l.privacyWrongPinError;
        input.clear();
      });
    } else if (first == null) {
      setState(() {
        first = pin;
        input.clear();
        error = null;
      });
    } else if (first != pin) {
      setState(() {
        error = l.privacyPinMismatchError;
        input.clear();
      });
    } else {
      Navigator.pop(context, pin);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final isVerifying =
        widget.verifyPin != null || widget.verifyPinAttempt != null;
    return AlertDialog(
      title: Text(
        isVerifying
            ? l.privacyPinVerifyTitle
            : first != null
                ? l.privacyPinConfirmTitle
                : widget.isChanging
                    ? l.privacyPinChangeTitle
                    : l.privacyPinSetupTitle,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isVerifying && widget.showLossWarning && first == null) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.secondaryContainer.withOpacity(0.55),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                l.privacyPinLossWarning,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSecondaryContainer,
                    ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: input,
            autofocus: true,
            obscureText: obscure,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: InputDecoration(
              helperText: l.privacyPinFormatHint,
              errorText: error,
              errorMaxLines: 3,
              suffixIcon: IconButton(
                onPressed: () => setState(() => obscure = !obscure),
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            onSubmitted: (_) => submit(),
          ),
          if (widget.verifyBiometric != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('privacy-dialog-biometric-btn'),
              onPressed: busy ? null : verifyWithBiometrics,
              icon: const Icon(Icons.fingerprint_rounded),
              label: Text(l.privacyUnlockWithBiometrics),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}
