import 'package:flutter/material.dart';

import '../tokens/ui_theme.dart';

/// Marca de MediOps: el pulso sobre un cuadro redondeado con el degradado de la marca.
///
/// La usan la barra de navegación, el ingreso y cualquier pantalla que lleve el logo.
class UiBrandMark extends StatelessWidget {
  const UiBrandMark({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.ui.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [c.primary, c.accentAlt],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.32),
        boxShadow: [BoxShadow(color: c.primaryShadow, blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: Icon(Icons.monitor_heart_rounded, color: c.onPrimary, size: size * 0.55),
    );
  }
}
