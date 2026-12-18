import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/di/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/anime.dart';

class TrailerButton extends ConsumerStatefulWidget {
  const TrailerButton(this.item, {super.key, required this.compact});

  final Anime item;
  final bool compact;

  @override
  ConsumerState<TrailerButton> createState() => _TrailerButtonState();
}

class _TrailerButtonState extends ConsumerState<TrailerButton> {
  bool _busy = false;

  Future<void> _play() async {
    if (_busy) return;
    final item = widget.item;
    bool active() =>
        mounted &&
        widget.item.id == item.id &&
        ModalRoute.isCurrentOf(context) == true;
    setState(() => _busy = true);
    try {
      if (item.hasLocalTrailer) {
        String? id;
        try {
          id = await ref
              .read(catalogRepositoryProvider)
              .localTrailerId(item.id);
        } catch (_) {
          // La bibliothèque peut avoir changé depuis l’ouverture de la fiche.
        }
        if (!mounted || !active()) return;
        if (id != null) {
          // La bande-annonce possède sa propre progression, distincte du film.
          await context.push('/player/$id?restart=1');
          return;
        }
      }
      for (final url in item.remoteTrailers) {
        if (!active()) return;
        try {
          if (await launchUrl(url, mode: LaunchMode.externalApplication)) {
            return;
          }
        } catch (_) {
          // Essayer le lien suivant fourni par Jellyfin.
        }
      }
      if (mounted && active()) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Bande-annonce indisponible.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return OutlinedButton.icon(
      onPressed: _busy ? null : _play,
      icon: _busy
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(Icons.movie_outlined, size: widget.compact ? 17 : 20),
      label: const Text('Bande-annonce', textAlign: TextAlign.center),
      style: OutlinedButton.styleFrom(
        minimumSize: Size(0, widget.compact ? 44 : 50),
        visualDensity: VisualDensity.standard,
        foregroundColor: p.textHigh,
        backgroundColor: p.surfaceRaised.withValues(alpha: .8),
        side: BorderSide(color: p.hairline),
        padding: EdgeInsets.symmetric(
          horizontal: widget.compact ? Space.xs : Space.lg,
        ),
        textStyle: Theme.of(context).textTheme.labelLarge
            ?.copyWith(fontSize: widget.compact ? 13 : 15),
      ),
    );
  }
}
