import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';

/// OTP-style verification code input with auto-obscure after delay.
class VerificationCodeInput extends HookWidget {
  const VerificationCodeInput({
    super.key,
    required this.controller,
    this.length = 6,
    this.onCompleted,
  });

  final TextEditingController controller;
  final int length;
  final ValueChanged<String>? onCompleted;

  @override
  Widget build(BuildContext context) {
    final focusNode = useFocusNode();
    final text = useValueListenable(controller).text;

    // Timestamps for auto-obscure after 5 seconds.
    final timestamps = useRef<Map<int, DateTime>>({});
    useStream(Stream.periodic(const Duration(milliseconds: 500)));

    final colors = AppColors.of(context);

    // Detect changes and update timestamps
    useEffect(() {
      void listener() {
        final currentText = controller.text;
        final now = DateTime.now();

        timestamps.value.removeWhere((key, value) => key >= currentText.length);

        for (int i = 0; i < currentText.length; i++) {
          if (!timestamps.value.containsKey(i)) {
            timestamps.value[i] = now;
          }
        }

        if (currentText.length == length) {
          onCompleted?.call(currentText);
        }
      }

      controller.addListener(listener);
      return () => controller.removeListener(listener);
    }, [controller, length, onCompleted]);

    bool isObscured(int index) {
      if (index >= text.length) return false;
      final timestamp = timestamps.value[index];
      if (timestamp == null) return false;

      final diff = DateTime.now().difference(timestamp);
      if (diff.inSeconds >= 5) return true;
      if (text.length > index + 1) return true;
      return false;
    }

    Widget buildBox(int index) {
      final isFilled = index < text.length;
      final isCurrent = index == text.length;
      final obscured = isObscured(index);

      String charToDisplay = '';
      if (isFilled) {
        charToDisplay = obscured ? '•' : text[index];
      }

      final borderColor = isCurrent
          ? colors.primary
          : isFilled
              ? colors.primary.withValues(alpha: 0.4)
              : colors.border;

      final backgroundColor = isFilled
          ? colors.primaryContainer.withValues(alpha: 0.4)
          : Colors.transparent;

      return GestureDetector(
        onTap: () => focusNode.requestFocus(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 48,
          height: 64,
          decoration: BoxDecoration(
            color: backgroundColor,
            border: Border.all(
              color: borderColor,
              width: isCurrent ? 2 : 1,
            ),
            borderRadius: AppDimensions.borderRadiusMd,
          ),
          alignment: Alignment.center,
          child: Text(
            charToDisplay,
            style: AppTypography.heading2(context).copyWith(
              color:
                  isFilled ? colors.textHeading : colors.textHint,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        // Invisible TextField for native keyboard & clipboard.
        Opacity(
          opacity: 0,
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: TextInputType.number,
            maxLength: length,
            autofocus: true,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(counterText: ''),
            onChanged: (val) {
              if (val.length == length) {
                focusNode.unfocus();
              }
            },
          ),
        ),
        // Visible UI
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(length, buildBox),
        ),
      ],
    );
  }
}
