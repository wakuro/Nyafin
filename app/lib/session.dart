import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'jellyfin.dart';

class Session extends ChangeNotifier {
  static const storage = FlutterSecureStorage(
    mOptions: MacOsOptions(
      accountName: 'fr.nyafin.nyafin',
      useDataProtectionKeyChain: false,
    ),
  );
  Jellyfin? api;
  bool busy = true, offline = false;
  String? error;
  String address = '', username = '';
  SharedPreferences? prefs;
  String device = '';
  void clearError() {
    error = null;
    offline = false;
    notifyListeners();
  }

  Future<void> start() async {
    busy = true;
    error = null;
    offline = false;
    notifyListeners();
    Jellyfin? saved;
    try {
      prefs = await SharedPreferences.getInstance();
      device =
          prefs!.getString('device') ??
          base64Url.encode(
            List.generate(24, (_) => Random.secure().nextInt(256)),
          );
      await prefs!.setString('device', device);
      final raw = await storage.read(key: 'session');
      if (raw != null) {
        saved = Jellyfin.restore(raw);
        address = saved.base.toString();
        username = saved.name;
        final me = await saved.get('Users/Me');
        if (me['Id'] != saved.userId) {
          throw const Failure('Le compte a changé. Reconnectez-vous.', 401);
        }
        _connect(saved);
      }
    } on Failure catch (e) {
      saved?.close();
      error = e.message;
      offline = e.status != 401;
      if (!offline) await _clear();
    } catch (_) {
      error = 'Impossible de restaurer la session sécurisée.';
      saved?.close();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void _connect(Jellyfin client) {
    api = client;
    client.onExpired = () {
      if (api == client) logout(expired: true);
    };
  }

  Future<void> login(String url, String user, String password) async {
    if (busy) return;
    busy = true;
    error = null;
    notifyListeners();
    Jellyfin? client;
    try {
      client = Jellyfin(serverUri(url), device);
      await client.login(user, password);
      try {
        await storage.write(key: 'session', value: client.session);
      } catch (_) {
        throw const Failure(
          'Impossible de sauvegarder la session. Vérifiez le trousseau de l’appareil.',
        );
      }
      _connect(client);
    } catch (e) {
      client?.close();
      error = problem(e);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _clear() async {
    try {
      await storage.delete(key: 'session');
    } catch (_) {
      error = 'Impossible d’effacer la session sécurisée.';
    }
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  }

  Future<void> logout({bool expired = false}) async {
    final old = api;
    api = null;
    offline = false;
    busy = true;
    old?.onExpired = null;
    address = expired ? old!.base.toString() : '';
    username = expired ? old!.name : '';
    error = expired ? 'Session expirée. Reconnectez-vous.' : null;
    notifyListeners();
    await _clear();
    if (!expired && old != null) {
      try {
        await old.post('Sessions/Logout').timeout(const Duration(seconds: 3));
      } catch (_) {
        error = 'Session locale fermée. Le serveur n’a pas confirmé la déconnexion.';
      }
    }
    old?.close();
    busy = false;
    notifyListeners();
  }
}
