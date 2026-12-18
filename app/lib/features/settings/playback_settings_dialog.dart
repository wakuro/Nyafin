import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/settings_repository.dart';
import 'playback_cache.dart';

class PlaybackSettingsDialog extends ConsumerStatefulWidget {
  const PlaybackSettingsDialog({super.key});

  @override
  ConsumerState<PlaybackSettingsDialog> createState() =>
      _PlaybackSettingsDialogState();
}

class _PlaybackSettingsDialogState
    extends ConsumerState<PlaybackSettingsDialog> {
  String? _original;
  late final SettingsRepository _repository;
  late final PlaybackCache _cache;
  int _revision = 0;
  String? _language;
  bool _busy = false;
  String? _error;

  bool get _dirty => _original != null && _original != _language;

  // Le brouillon appartient au profil qui a ouvert le dialogue. Ne pas le
  // réutiliser si le fournisseur est remplacé pendant une requête.
  bool _sameAccount() {
    if (!mounted) return false;
    if (identical(_repository, ref.read(settingsRepositoryProvider))) {
      return true;
    }
    if (ModalRoute.of(context)?.isCurrent == true) Navigator.of(context).pop();
    return false;
  }

  @override
  void initState() {
    super.initState();
    _repository = ref.read(settingsRepositoryProvider);
    _cache = ref.read(playbackCacheProvider);
    if (_cache.value case final prefs?) _apply(prefs);
    if (!_cache.consumePreload()) _load();
  }

  void _apply(Preferences prefs) {
    _original = _language = Preferences.preferredVersion(prefs.preferredLangs);
  }

  Future<void> _load() async {
    if (_busy) return;
    final revision = ++_revision;
    final background = _original != null;
    setState(() {
      _busy = !background;
      _error = null;
    });
    final result = await _cache.refresh();
    if (!_sameAccount() || revision != _revision || (background && _dirty)) {
      return;
    }
    setState(() {
      _busy = false;
      _error = result.errorOrNull?.message;
      final prefs = result.valueOrNull;
      if (prefs == null) return;
      _apply(prefs);
    });
  }

  Future<void> _save() async {
    if (_busy || !_dirty || !_sameAccount()) return;
    _revision++;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await _repository.updatePlaybackPreferences(
        preferredLangs: [_language!],
      );
      if (!mounted || !_sameAccount()) return;
      if (saved.isOk) {
        _cache.saved(saved.valueOrNull);
        Navigator.of(context).pop(true);
      } else {
        setState(() => _error = saved.errorOrNull!.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _close() async {
    if (_busy && _original != null) return;
    if (_dirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Quitter sans enregistrer ?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Continuer à modifier'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Abandonner les modifications'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: !_dirty && (!_busy || _original == null),
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _close();
    },
    child: AlertDialog(
      scrollable: true,
      title: const Text('Lecture'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ce choix s’applique à ce profil sur cet appareil uniquement.',
            ),
            const SizedBox(height: Space.md),
            if (_original != null) ...[
              Text(
                'Langue préférée',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Wrap(
                spacing: Space.xs,
                children: [
                  for (final language in ['vostfr', 'vf'])
                    ChoiceChip(
                      label: Text(language.toUpperCase()),
                      selected: _language == language,
                      onSelected: _busy
                          ? null
                          : (_) => setState(() {
                              _language = language;
                              _error = null;
                            }),
                    ),
                ],
              ),
              Text(
                _language == 'vf'
                    ? 'Sinon, VOSTFR (audio original sous-titré en français).'
                    : 'Sinon, VF (audio français).',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (_busy)
              LinearProgressIndicator(
                semanticsLabel: _original == null
                    ? 'Chargement des préférences'
                    : 'Mise à jour des préférences',
              ),
            if (_error != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: context.palette.danger),
                ),
              ),
            if (!_busy && _original == null)
              TextButton(onPressed: _load, child: const Text('Réessayer')),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy && _original != null ? null : _close,
          child: const Text('Fermer'),
        ),
        if (_original != null)
          FilledButton(
            onPressed: _dirty && !_busy ? _save : null,
            child: Text(_busy ? 'Enregistrement…' : 'Enregistrer'),
          ),
      ],
    ),
  );
}
