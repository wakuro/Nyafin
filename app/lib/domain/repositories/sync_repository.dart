import '../../core/result.dart';
import '../entities/user_anime_state.dart';

/// Reçu d'une écriture locale validée. L'annulation reste liée au dépôt et
/// à la session qui ont enregistré l'ajout, même après avoir quitté la fiche.
class LibraryChange {
  const LibraryChange(this.state, {this.undo});

  final UserAnimeState state;
  final Future<Result<Unit, AppFailure>> Function()? undo;
}
