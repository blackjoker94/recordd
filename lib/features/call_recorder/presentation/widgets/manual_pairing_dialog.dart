import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/digit_normalizer.dart';
import '../cubit/call_recorder_cubit.dart';
import '../cubit/call_recorder_state.dart';

Future<void> showManualPairingDialog(
  BuildContext context, {
  required AppStrings strings,
  required AppTypography typo,
}) {
  final cubit = context.read<CallRecorderCubit>();
  return showDialog<void>(
    context: context,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: _ManualPairingDialog(strings: strings, typo: typo),
    ),
  );
}

class _ManualPairingDialog extends StatefulWidget {
  const _ManualPairingDialog({
    required this.strings,
    required this.typo,
  });

  final AppStrings strings;
  final AppTypography typo;

  @override
  State<_ManualPairingDialog> createState() => _ManualPairingDialogState();
}

class _ManualPairingDialogState extends State<_ManualPairingDialog> {
  final TextEditingController _portController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _portController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final portText = normalizeAsciiDigits(_portController.text).trim();
    final port = int.tryParse(portText) ?? -1;
    final code = normalizeAsciiDigits(_codeController.text)
        .replaceAll(RegExp(r'[\s-]+'), '');
    if (port < 1 || port > 65535 || !isSixAsciiDigits(code)) {
      setState(() => _errorText = widget.strings.wirelessInvalidInputBanner);
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    final cubit = context.read<CallRecorderCubit>();
    final ok = await cubit.pairWirelessManual(
      port: port,
      pairingCode: code,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      final current = cubit.state;
      final banner = current is CallRecorderReady ? current.banner : null;
      final err = switch (banner) {
        WirelessInvalidInputBanner() =>
          widget.strings.wirelessInvalidInputBanner,
        ErrorMessageBanner(:final message) => message,
        UnexpectedErrorBanner() => widget.strings.genericErrorBanner,
        _ => widget.strings.genericErrorBanner,
      };
      setState(() {
        _submitting = false;
        _errorText = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final t = widget.typo;
    return AlertDialog(
      backgroundColor: AppColors.surfaceModal,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(s.manualPairingTitle, style: t.headlineMd),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.manualPairingSubtitle, style: t.bodySm),
          const SizedBox(height: 14),
          TextField(
            controller: _portController,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            style: t.monoMd.copyWith(color: AppColors.textPrimary),
            decoration: InputDecoration(
              labelText: s.manualPortLabel,
              hintText: '37891',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _codeController,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            maxLength: 8,
            style: t.monoMd.copyWith(color: AppColors.textPrimary),
            decoration: InputDecoration(
              labelText: s.manualCodeLabel,
              hintText: '123456',
              counterText: '',
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              style: t.bodySm.copyWith(color: AppColors.signalCrimson),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(s.manualPairSubmitBtn),
        ),
      ],
    );
  }
}
