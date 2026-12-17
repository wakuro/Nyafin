import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nyafin/jellyfin.dart';

void main() {
  test('Le client se présente au serveur sous le nom Nyafin', () {
    final api = Jellyfin(serverUri('https://example.org'), 'device');
    expect(api.headers['Authorization'], contains('Client="Nyafin"'));
    api.close();
  });
  test('Préserve le préfixe et refuse les identifiants dans l’adresse', () {
    expect(serverUri(' https://host/jf/ ').path, '/jf/');
    expect(
      serverUri('http://host:8096/jf').resolve('Items').toString(),
      'http://host:8096/jf/Items',
    );
    for (final invalid in [
      'file:///tmp',
      'https://joe:pw@server',
      'server',
      'https://host?key=x',
    ]) {
      expect(() => serverUri(invalid), throwsFormatException);
    }
  });
  test('Authentifie sous un préfixe, stocke uniquement la session et expire sur 401', () async {
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => http.close(force: true));
    final routes = <String>[];
    http.listen((request) async {
      final path = request.uri.path;
      routes.add(path);
      final auth = request.headers.value('Authorization')!;
      expect(auth, contains('Client="Nyafin"'));
      final res = request.response..headers.contentType = ContentType.json;
      if (path.endsWith('Public')) {
        res.write('{"ServerName":"Salon","Id":"abc"}');
      } else if (path.endsWith('AuthenticateByName')) {
        expect(jsonDecode(await utf8.decoder.bind(request).join()), {
          'Username': 'Ada',
          'Pw': 'secret',
        });
        res.write('{"AccessToken":"token1","User":{"Id":"u","Name":"Ada"}}');
      } else {
        expect(auth, contains('Token="token1"'));
        res.statusCode = 401;
      }
      await res.close();
    });
    final api = Jellyfin(
      serverUri('http://127.0.0.1:${http.port}/jf'),
      'device',
    );
    await api.login('Ada', 'secret');
    expect(api.session, isNot(contains('secret')));
    final restored = Jellyfin.restore(api.session);
    var expired = false;
    restored.onExpired = () => expired = true;
    await expectLater(restored.get('Users/Me'), throwsA(isA<Failure>()));
    expect(expired, isTrue);
    expect(routes, [
      '/jf/System/Info/Public',
      '/jf/Users/AuthenticateByName',
      '/jf/Users/Me',
    ]);
  });
}
