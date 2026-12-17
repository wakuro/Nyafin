import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

typedef Json = Map<String, dynamic>;

Uri serverUri(String input) {
  final uri = Uri.parse(input.trim());
  if (!['https', 'http'].contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.host.contains('%20')) {
    throw const FormatException('Adresse invalide');
  }
  return uri.replace(path: '${uri.path.replaceFirst(RegExp(r'/+$'), '')}/');
}

class Failure implements Exception {
  const Failure(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

String problem(Object? error) => switch (error) {
  Failure f => f.message,
  FormatException() =>
    'Vérifiez l’adresse, avec http:// ou https:// et le port si nécessaire.',
  _ => 'Réponse inattendue. Vérifiez le serveur et réessayez.',
};

class Jellyfin {
  Jellyfin(this.base, this.device)
    : _dio = Dio(
        BaseOptions(
          baseUrl: base.toString(),
          followRedirects: false,
          connectTimeout: const Duration(seconds: 9),
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
  final Uri base;
  final String device;
  final Dio _dio;
  String _token = '', userId = '', name = '', server = '';
  void Function()? onExpired;

  Map<String, String> get headers => {
    'Authorization':
        'MediaBrowser Client="Nyafin", Device="${Platform.operatingSystem}", DeviceId="$device", Version="1.0.0"${_token.isEmpty ? '' : ', Token="$_token"'}',
  };
  String get session => jsonEncode({
    'base': '$base',
    'device': device,
    'token': _token,
    'id': userId,
    'name': name,
    'server': server,
  });
  factory Jellyfin.restore(String session) {
    final map = jsonDecode(session);
    return Jellyfin(serverUri(map['base']), map['device'])
      .._token = map['token']
      ..userId = map['id']
      ..name = map['name']
      ..server = map['server'];
  }

  Future<void> login(String username, String password) async {
    final info = await get('System/Info/Public');
    if (info is! Json || info['Id'] == null || info['ServerName'] == null) {
      throw const Failure('Aucun serveur Jellyfin à cette adresse.');
    }
    server = info['ServerName'];
    final data = await post(
      'Users/AuthenticateByName',
      data: {'Username': username.trim(), 'Pw': password},
    );
    userId = data['User']['Id'];
    name = data['User']['Name'];
    _token = data['AccessToken'];
  }

  Future<dynamic> get(String path, [Json query = const {}]) =>
      _request('GET', path, query);
  Future<dynamic> post(String path, {Object? data, Json query = const {}}) =>
      _request('POST', path, query, data);
  Future<dynamic> delete(String path, [Json query = const {}]) =>
      _request('DELETE', path, query);
  Future<dynamic> _request(
    String method,
    String path,
    Json query, [
    Object? data,
  ]) async {
    try {
      final result = await _dio.request(
        path,
        data: data,
        queryParameters: query,
        options: Options(method: method, headers: headers),
      );
      return result.data;
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 401 && _token.isNotEmpty) onExpired?.call();
      throw Failure(switch (code) {
        401 =>
          _token.isEmpty
              ? 'Identifiant ou mot de passe incorrect.'
              : 'Session expirée. Reconnectez-vous.',
        403 => 'Accès refusé par le serveur.',
        404 => 'Adresse ou contenu introuvable sur le serveur.',
        301 ||
        302 ||
        307 ||
        308 => 'Utilisez l’adresse finale du serveur, après redirection.',
        null => 'Serveur inaccessible. Vérifiez votre connexion, l’adresse et le certificat.',
        _ => 'Erreur du serveur Jellyfin ($code).',
      }, code);
    }
  }

  bool isClosed = false;
  void close() {
    isClosed = true;
    onExpired = null;
    _dio.close(force: true);
  }
}
