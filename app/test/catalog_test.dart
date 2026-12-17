import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaniflix/catalog.dart';
import 'package:nyaniflix/core/theme/app_theme.dart';
import 'package:nyaniflix/jellyfin.dart';
import 'package:nyaniflix/session.dart';

class Library extends Jellyfin {
  Library() : super(Uri.parse('http://localhost/'), 'device');
  bool favorite = false;
  @override
  Future<dynamic> get(String path, [Json query = const {}]) async {
    final movie = {
      'Name': 'Lune',
      'Id': 'm',
      'Type': 'Movie',
      'UserData': {'IsFavorite': favorite},
    };
    if (path == 'UserViews') {
      return {
        'Items': [
          {'Name': 'Mes animés', 'Id': 'a', 'CollectionType': 'mixed'},
          {'Name': 'Albums', 'Id': 'b', 'CollectionType': 'music'},
        ],
      };
    }
    if (path == 'Items/m') return movie;
    if (path == 'Items') {
      return {
        'Items': [movie],
        'TotalRecordCount': 1,
      };
    }
    return {'Items': []};
  }

  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    Json query = const {},
  }) async {
    if (path == 'UserFavoriteItems/m') favorite = true;
    return {};
  }
}

void main() {
  for (final size in [const Size(360, 720), const Size(1360, 820)]) {
    testWidgets('Bibliothèque mixte, détail et favori ($size)', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final api = Library();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Catalog(api: api, session: Session()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Albums'), findsNothing);
      expect(find.text('Mes animés'), findsWidgets);
      await tester.tap(find.text('Mes animés').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lune').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ajouter aux favoris'));
      await tester.pumpAndSettle();
      expect(api.favorite, isTrue);
      expect(find.byTooltip('Retirer des favoris'), findsOneWidget);
    });
  }
}
