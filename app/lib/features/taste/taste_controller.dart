import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../domain/entities/anime.dart';
import '../home/home_controller.dart';

/// Nombre d'œuvres retenues de chaque côté.
///
/// Cinq : assez pour dessiner un goût, assez peu pour que la saisie reste un
/// plaisir. Au-delà, l'écran devient un formulaire et se fait abandonner.
const kTasteMaxPerSide = 5;

class TasteState {
  const TasteState({
    this.loved = const [],
    this.disliked = const [],
    this.results = const [],
    this.query = '',
    this.loading = true,
    this.loadError,
    this.searching = false,
    this.saving = false,
    this.conflict = false,
    this.error,
    this.saved = false,
  });

  final List<AnimeCard> loved;
  final List<AnimeCard> disliked;
  final List<AnimeCard> results;
  final String query;
  final bool loading;
  final String? loadError;
  final bool searching;
  final bool saving;
  final bool conflict;
  final String? error;
  final bool saved;

  bool get canSubmit => !conflict && loadError == null && !loading && !saving;

  bool contains(String id) =>
      loved.any((a) => a.id == id) || disliked.any((a) => a.id == id);

  TasteState copyWith({
    List<AnimeCard>? loved,
    List<AnimeCard>? disliked,
    List<AnimeCard>? results,
    String? query,
    bool? loading,
    String? loadError,
    bool? searching,
    bool? saving,
    bool? conflict,
    String? error,
    bool clearError = false,
    bool? saved,
  }) => TasteState(
    loved: loved ?? this.loved,
    disliked: disliked ?? this.disliked,
    results: results ?? this.results,
    query: query ?? this.query,
    loading: loading ?? this.loading,
    loadError: loadError ?? this.loadError,
    searching: searching ?? this.searching,
    saving: saving ?? this.saving,
    conflict: conflict ?? this.conflict,
    error: clearError ? null : (error ?? this.error),
    saved: saved ?? this.saved,
  );
}

class TasteController extends StateNotifier<TasteState> {
  TasteController(this._ref) : super(const TasteState()) {
    unawaited(_load());
  }

  final Ref _ref;
  Timer? _debounce;
  TasteSelection? _original;

  Future<void> _load() async {
    final hero = _ref.read(heroTasteProvider.notifier);
    final cached = hero.recentSelection;
    if (cached != null) {
      _original = cached;
      state = state.copyWith(
        loading: false,
        loved: cached.loved,
        disliked: cached.disliked,
      );
      return;
    }
    final result = await hero.loadSelection();
    if (!mounted) return;
    if (result.valueOrNull case final selection?) {
      _original = selection;
      unawaited(hero.updateTaste(selection));
    }
    // Le PUT remplace les deux listes : une lecture en échec ne signifie
    // jamais que le compte n'a encore aucun goût enregistré.
    state = result.when(
      ok: (selection) => state.copyWith(
        loading: false,
        loved: selection.loved,
        disliked: selection.disliked,
      ),
      err: (failure) =>
          state.copyWith(loading: false, loadError: failure.message),
    );
  }

  /// La recherche est temporisée : sans cela, chaque frappe partirait au
  /// serveur et les réponses reviendraient dans le désordre.
  void search(String query) {
    state = state.copyWith(query: query, clearError: true);
    _debounce?.cancel();

    if (query.trim().length < 2) {
      state = state.copyWith(results: const [], searching: false);
      return;
    }

    state = state.copyWith(searching: true);
    _debounce = Timer(const Duration(milliseconds: 120), () async {
      final result = await _ref.read(catalogRepositoryProvider).search(query);
      if (!mounted || state.query != query) return;
      state = state.copyWith(
        searching: false,
        results: result.valueOrNull ?? const [],
      );
    });
  }

  /// Une œuvre déjà citée bascule de camp plutôt que d'être ajoutée deux
  /// fois : la même œuvre ne peut pas être aimée *et* rejetée.
  void toggle(AnimeCard card, {required bool loveIt}) {
    final loved = [...state.loved]..removeWhere((a) => a.id == card.id);
    final disliked = [...state.disliked]..removeWhere((a) => a.id == card.id);

    final wasThere = loveIt
        ? state.loved.any((a) => a.id == card.id)
        : state.disliked.any((a) => a.id == card.id);

    if (!wasThere) {
      final target = loveIt ? loved : disliked;
      if (target.length >= kTasteMaxPerSide) {
        state = state.copyWith(error: _fullMessage(loveIt));
        return;
      }
      target.add(card);
    }

    state = state.copyWith(
      loved: loved,
      disliked: disliked,
      clearError: true,
      saved: false,
    );
  }

  String _fullMessage(bool loveIt) => loveIt
      ? 'Cinq œuvres aimées au maximum.'
      : 'Cinq œuvres rejetées au maximum.';

  Future<void> submit() async {
    if (!state.canSubmit) return;
    final submitted = state;
    state = state.copyWith(saving: true, clearError: true);

    final catalog = _ref.read(catalogRepositoryProvider);
    final check = await catalog.getTaste();
    if (!mounted) return;
    final current = check.valueOrNull;
    if (current == null) {
      state = state.copyWith(saving: false, error: check.errorOrNull!.message);
      return;
    }
    Set<String> ids(List<AnimeCard> cards) => {
      for (final card in cards) card.id,
    };
    final original = _original!;
    if (!setEquals(ids(original.loved), ids(current.loved)) ||
        !setEquals(ids(original.disliked), ids(current.disliked))) {
      unawaited(_ref.read(heroTasteProvider.notifier).updateTaste(current));
      state = state.copyWith(
        saving: false,
        conflict: true,
        error: 'Vos goûts ont changé. Rechargez-les avant de modifier votre choix.',
      );
      return;
    }
    if (submitted.loved != state.loved ||
        submitted.disliked != state.disliked) {
      state = state.copyWith(saving: false);
      return;
    }
    final result = await catalog.setTaste(
      lovedIds: submitted.loved.map((a) => a.id).toList(),
      dislikedIds: submitted.disliked.map((a) => a.id).toList(),
    );
    if (!mounted) return;

    // Chaque modification remplace les listes. Une réponse à l'ancienne
    // sélection met à jour l'accueil, mais ne valide pas le nouveau brouillon.
    if (submitted.loved != state.loved ||
        submitted.disliked != state.disliked) {
      state = state.copyWith(saving: false);
    } else {
      state = result.when(
        ok: (selection) => state.copyWith(
          saving: false,
          saved: true,
          loved: selection.loved,
          disliked: selection.disliked,
        ),
        err: (failure) => state.copyWith(saving: false, error: failure.message),
      );
    }

    // Le carrousel est reclassé localement, sans recharger les fournisseurs.
    if (result.valueOrNull case final selection?) {
      _original = selection;
      unawaited(_ref.read(heroTasteProvider.notifier).updateTaste(selection));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}

final tasteControllerProvider =
    StateNotifierProvider.autoDispose<TasteController, TasteState>(
      TasteController.new,
    );
