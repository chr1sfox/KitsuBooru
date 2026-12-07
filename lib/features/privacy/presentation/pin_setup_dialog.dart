import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/security/app_lock_service.dart';
import '../../../l10n/generated/app_localizations.dart';

Future<String?> showPinSetupDialog(BuildContext context,
        {bool isChanging = false}) =>
    showDialog<String>(
        context: context, builder: (_) => _PinDialog(isChanging: isChanging));
Future<bool> showPinVerifyDialog(BuildContext context,
        {required Future<bool> Function(String) verifyPin}) async =>
    await showDialog<bool>(
        context: context, builder: (_) => _PinDialog(verifyPin: verifyPin)) ??
    false;

class _PinDialog extends StatefulWidget {
  const _PinDialog({this.isChanging = false, this.verifyPin});
  final bool isChanging;
  final Future<bool> Function(String)? verifyPin;
  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final input = TextEditingController();
  String? first;
  String? error;
  bool busy = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final l = AppLocalizations.of(context);
    final pin = input.text;
    if (!AppLockService.isValidPinFormat(pin) || busy) {
      setState(() => error = l.privacyPinFormatHint);
      return;
    }
    if (widget.verifyPin != null) {
      setState(() => busy = true);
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
    return AlertDialog(
      title: Text(widget.verifyPin != null
          ? l.privacyPinVerifyTitle
          : first != null
              ? l.privacyPinConfirmTitle
              : widget.isChanging
                  ? l.privacyPinChangeTitle
                  : l.privacyPinSetupTitle),
      content: TextField(
          controller: input,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6)
          ],
          decoration: InputDecoration(
              helperText: l.privacyPinFormatHint, errorText: error),
          onSubmitted: (_) => submit()),
      actions: [
        TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(
            onPressed: busy ? null : submit,
            child: Text(MaterialLocalizations.of(context).okButtonLabel))
      ],
    );
  }
}
