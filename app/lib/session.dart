import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'jellyfin.dart';
import 'shared/widgets/clay/clay_button.dart';

const palettes = {
  'Iris': Color(0xff57448c),
  'Océan': Color(0xff305e78),
  'Prune': Color(0xff643e5b),
  'Sauge': Color(0xff44654c),
  'Ambre': Color(0xff805120),
  'Corail': Color(0xff913f42),
  'Lagon': Color(0xff246761),
  'Ardoise': Color(0xff4a5264),
};

class Session extends ChangeNotifier {
  static const storage = FlutterSecureStorage();
  Jellyfin? api;
  bool busy = true, offline = false;
  String? error;
  String address = '', username = '', palette = 'Iris';
  ThemeMode mode = ThemeMode.dark;
  SharedPreferences? prefs;
  String device = '';
  void appearance(String color, ThemeMode theme) {
    palette = color;
    mode = theme;
    prefs?.setString('palette', color);
    prefs?.setString('theme', theme.name);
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
      palette = prefs!.getString('palette') ?? palette;
      mode = ThemeMode.values.asNameMap()[prefs!.getString('theme')] ?? mode;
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

class Login extends StatefulWidget {
  const Login(this.session, {super.key});
  final Session session;
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  late final url = TextEditingController(text: widget.session.address);
  late final user = TextEditingController(text: widget.session.username);
  final password = TextEditingController();
  final form = GlobalKey<FormState>();
  bool visible = false;
  @override
  void dispose() {
    url.dispose();
    user.dispose();
    password.dispose();
    super.dispose();
  }

  void submit() {
    if (form.currentState!.validate()) {
      widget.session.login(url.text, user.text, password.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session,
        theme = Theme.of(context),
        colors = theme.colorScheme;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -.7),
            radius: 1.15,
            colors: [
              colors.primaryContainer.withValues(alpha: .5),
              theme.scaffoldBackgroundColor,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: Image.asset('assets/mark.png', width: 80),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Nyaniflix',
                        style: theme.textTheme.headlineLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Connexion à votre serveur Jellyfin',
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 30),
                      if (!s.offline) ...[
                        TextFormField(
                          controller: url,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Adresse du serveur',
                            hintText: 'https://jellyfin.exemple.fr',
                            prefixIcon: Icon(Icons.dns_outlined),
                          ),
                          validator: (v) {
                            try {
                              serverUri(v!);
                              return null;
                            } catch (_) {
                              return 'Adresse attendue : http://192.168.1.10:8096';
                            }
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: user,
                          autocorrect: false,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Nom d’utilisateur',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                          validator: (v) => v!.trim().isEmpty
                              ? 'Indiquez votre identifiant'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: password,
                          obscureText: !visible,
                          enableSuggestions: false,
                          autocorrect: false,
                          onFieldSubmitted: (_) => submit(),
                          decoration: InputDecoration(
                            labelText: 'Mot de passe',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: visible ? 'Masquer' : 'Afficher',
                              onPressed: () =>
                                  setState(() => visible = !visible),
                              icon: Icon(
                                visible
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (s.error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 18),
                          child: Text(
                            s.error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.error),
                          ),
                        ),
                      const SizedBox(height: 24),
                      ClayButton(
                        label: s.busy
                            ? 'Connexion…'
                            : s.offline
                            ? 'Réessayer'
                            : 'Se connecter',
                        expand: true,
                        icon: Icons.arrow_forward_rounded,
                        variant: ClayVariant.primary,
                        onPressed: s.busy
                            ? null
                            : s.offline
                            ? s.start
                            : submit,
                      ),
                      if (s.offline)
                        TextButton(
                          onPressed: s.busy ? null : () => s.logout(),
                          child: const Text('Oublier ce serveur'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
