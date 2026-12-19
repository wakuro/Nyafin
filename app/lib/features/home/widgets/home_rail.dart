import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_shell.dart';
import '../../../shared/widgets/media/media_rail.dart';

/// Sur une petite fenêtre, le titre et sa légende précèdent le rail sur
/// deux lignes libres. Le rail bureau conserve ses flèches et son survol.
class HomeRail extends StatelessWidget {
  const HomeRail({
    super.key,
    required this.title,
    this.titleStyle,
    this.subtitle,
    this.trailing,
    this.inline = false,
    required this.itemCount,
    required this.itemWidth,
    this.itemWidthAt,
    required this.itemHeight,
    required this.itemBuilder,
  });

  final String title;
  final TextStyle? titleStyle;
  final String? subtitle;
  final Widget? trailing;
  final bool inline;
  final int itemCount;
  final double itemWidth;
  final double Function(int index)? itemWidthAt;
  final double itemHeight;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context);
    final width = MediaQuery.sizeOf(context).width;
    if (inline) {
      assert(itemCount == 1);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: text.headlineSmall)),
              ?trailing,
            ],
          ),
          const SizedBox(height: Space.sm),
          Expanded(child: itemBuilder(context, 0)),
        ],
      );
    }
    // Le titre personnalisé contient parfois le titre complet d'une œuvre.
    // MediaRail garde son titre sur une seule ligne, sans limite de largeur.
    if (width >= 1000 && scale.scale(16) <= 16 && title.length < 48) {
      return MediaRail(
        title: title,
        subtitle: subtitle,
        trailing: trailing,
        itemCount: itemCount,
        itemWidth: itemWidth,
        itemWidthAt: itemWidthAt,
        itemHeight: itemHeight,
        itemBuilder: itemBuilder,
      );
    }
    final phone = AppShell.isPhone(context);
    final gutter = phone
        ? 20.0
        : width < 720
        ? Space.md
        : Space.gutter;
    final heading = Semantics(
      header: true,
      child: Text(
        title,
        style:
            titleStyle ??
            (phone
                ? text.headlineSmall?.copyWith(
                    letterSpacing: -.65,
                    fontWeight: FontWeight.w700,
                  )
                : text.headlineSmall),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (phone && scale.scale(16) > 22) ...[
                heading,
                ?trailing,
              ] else
                Row(
                  children: [
                    Expanded(child: heading),
                    ?trailing,
                  ],
                ),
              if (subtitle != null) ...[
                const SizedBox(height: Space.xxs),
                Text(subtitle!, style: text.bodySmall),
              ],
            ],
          ),
        ),
        SizedBox(height: phone ? Space.xxs : Space.md),
        SizedBox(
          height: itemHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: gutter),
            itemCount: itemCount,
            separatorBuilder: (_, _) =>
                SizedBox(width: phone ? Space.sm : Space.md),
            itemBuilder: (context, index) => SizedBox(
              width: itemWidthAt?.call(index) ?? itemWidth,
              child: itemBuilder(context, index),
            ),
          ),
        ),
      ],
    );
  }
}
