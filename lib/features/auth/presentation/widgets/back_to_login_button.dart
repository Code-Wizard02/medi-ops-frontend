import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/widgets/app_ghost_button.dart';

class BackToLoginButton extends StatelessWidget {
  const BackToLoginButton({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AppGhostButton(
        icon: LucideIcons.arrowLeft,
        label: 'Volver al inicio de sesión',
        onPressed: () => context.go('/'),
      ),
    );
  }
}