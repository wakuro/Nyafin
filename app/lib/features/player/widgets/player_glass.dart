import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Les éléments superposés à la vidéo gardent le même contraste en thème clair.
class PlayerGlass extends StatelessWidget {
  const PlayerGlass({
    super.key,
    required this.child,
    required this.radius,
    required this.color,
    this.onClose,
  });

  static const accent = Color(0xfff5c2df);
  static const high = Color(0xfffffafd);
  static const muted = Color(0xffd3c4cf);
  static const line = Color(0x28ffffff);

  final Widget child;
  final double radius;
  final Color color;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final border = BorderRadius.circular(radius);
    final glass = ClipRRect(
      borderRadius: border,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Material(
          color: color,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: line),
            borderRadius: border,
          ),
          child: child,
        ),
      ),
    );
    final close = onClose;
    if (close == null) return glass;
    return Semantics(
      container: true,
      onDismiss: close,
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
        child: Focus(autofocus: true, child: glass),
      ),
    );
  }
}
