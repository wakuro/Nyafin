import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import 'clay_surface.dart';

/// Barre de progression fine, creusée dans son fond.
///
/// Utilisée sous les affiches de « Continuer à regarder » : elle doit se
/// lire d'un coup d'œil à 3 px de haut, donc pas d'ombre portée ici, juste
/// le creux et le remplissage clair.
class ClayProgressBar extends StatelessWidget {
  const ClayProgressBar({
    super.key,
    required this.value,
    this.height = 5,
    this.color,
    this.trackColor,
    this.radius,
  });

  /// Entre 0 et 1.
  final double value;
  final double height;
  final Color? color;
  final Color? trackColor;
  final BorderRadius? radius;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = radius ?? BorderRadius.circular(height);

    return ClaySurface(
      relief: ClayRelief.flat,
      depth: Depth.background,
      // Un rail clair, et non `surfaceSunken` : celui-ci vaut 5,8 % de
      // luminosité, peint sur des tuiles déjà sombres. La barre existait donc
      // bien sous chaque vignette entamée — elle était simplement noire sur
      // noir, et rien ne disait d'un coup d'œil où l'on en était.
      color: trackColor ?? p.textLow.withValues(alpha: 0.22),
      borderRadius: r,
      height: height,
      clipBehavior: Clip.antiAlias,
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: value.clamp(0.0, 1.0),
          // `heightFactor` autant que `widthFactor` : l'enfant est un
          // `DecoratedBox` sans enfant, donc sans hauteur propre. Posé dans
          // un `Align`, il recevait des contraintes lâches et se réduisait à
          // zéro pixel — le remplissage était bien calculé, bien coloré, et
          // haut de rien. C'est la leçon déjà tirée sur la barre du lecteur,
          // jamais reportée ici.
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                colors: [p.accent, color ?? p.accentSoft],
              ),
              boxShadow: [
                BoxShadow(
                  color: (color ?? p.accentSoft).withValues(alpha: 0.45),
                  blurRadius: 10,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
