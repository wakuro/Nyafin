import 'package:flutter/material.dart';

import '../../session.dart';
import '../../jellyfin.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/brand_mark.dart';
import '../../shared/widgets/clay/clay_button.dart';
import '../../shared/widgets/clay/clay_field.dart';
import '../../shared/widgets/clay/clay_surface.dart';
import '../../shared/widgets/spatial/ambient_backdrop.dart';

class AuthForm extends StatefulWidget {
  const AuthForm({super.key, required this.session});
  final Session session;
  bool get loading => session.busy;
  String? get failure => session.error;

  @override
  State<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<AuthForm> {
  late final _name = TextEditingController(text: widget.session.address);
  late final _email = TextEditingController(text: widget.session.username);
  final _password = TextEditingController();
  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _failureKey = GlobalKey();
  bool _obscure = true;
  bool _validate = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(AuthForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session.offline) {
      _name.text = widget.session.address;
      _email.text = widget.session.username;
    }
    if (widget.failure != null) {
      _reveal(() => _failureKey.currentContext);
    }
  }

  // Attendre que le message ait pris sa place avant de le faire défiler.
  void _reveal(BuildContext? Function() target) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final anchor = target();
      if (anchor != null) Scrollable.ensureVisible(anchor, alignment: 0.3);
    });
  }

  String? get _nameError {
    try {
      serverUri(_name.text);
      return null;
    } catch (_) {
      return 'Adresse attendue : http://192.168.1.10:8096';
    }
  }

  String? get _emailError =>
      _email.text.trim().isEmpty ? 'Indiquez votre identifiant.' : null;

  void _changed(String _) {
    if (widget.failure != null) {
      widget.session.clearError();
    }
    if (_validate) setState(() {});
  }

  void _submit() {
    if (widget.loading) return;
    final invalid = [
      if (_nameError != null) _nameFocus,
      if (_emailError != null) _emailFocus,
    ];
    setState(() => _validate = invalid.isNotEmpty);
    if (invalid.isNotEmpty) {
      invalid.first.requestFocus();
      _reveal(() => invalid.first.context);
      return;
    }
    widget.session.login(_name.text, _email.text, _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final compact = MediaQuery.sizeOf(context).width < 460;
    return Scaffold(
      backgroundColor: p.canvas,
      body: AmbientBackdrop(
        tone: p.brand,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.xs),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: ClaySurface(
                  depth: Depth.overlay,
                  color: p.surface,
                  borderRadius: Radii.rXl,
                  border: Border.all(color: p.hairline),
                  padding: EdgeInsets.all(compact ? Space.md : Space.xl),
                  child: AutofillGroup(
                    onDisposeAction: AutofillContextAction.cancel,
                    child: _fields(context, compact),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fields(BuildContext context, bool compact) {
    final text = Theme.of(context).textTheme;
    final busy = widget.loading;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const BrandMark(width: 44),
            const SizedBox(width: Space.sm),
            Flexible(
              child: Text(
                'Nyafin',
                style: compact ? text.titleMedium : text.headlineSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        Semantics(
          header: true,
          child: Text(
            'Bienvenue sur Nyafin',
            style: compact ? text.headlineSmall : text.headlineMedium,
          ),
        ),
        const SizedBox(height: Space.xs),
        Text(
          'Connectez-vous à votre serveur Jellyfin.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: Space.lg),
        ClayTextField(
          key: const Key('server'),
          controller: _name,
          focusNode: _nameFocus,
          label: 'Adresse du serveur',
          hintText: 'https://jellyfin.exemple.fr',
          keyboardType: TextInputType.url,
          autocorrect: false,
          icon: Icons.dns_outlined,
          autofocus: !compact,
          textInputAction: TextInputAction.next,
          errorText: _validate ? _nameError : null,
          onChanged: _changed,
        ),
        const SizedBox(height: Space.md),
        ClayTextField(
          key: const Key('username'),
          controller: _email,
          focusNode: _emailFocus,
          label: 'Nom d’utilisateur',
          icon: Icons.person_outline_rounded,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.username],
          autocorrect: false,
          errorText: _validate ? _emailError : null,
          onChanged: _changed,
        ),
        const SizedBox(height: Space.md),
        _passwordField(),
        if (widget.failure case final failure?) ...[
          const SizedBox(height: Space.md),
          Semantics(
            key: _failureKey,
            liveRegion: true,
            child: Text(
              failure,
              style: text.bodyMedium?.copyWith(color: context.palette.danger),
            ),
          ),
        ],
        const SizedBox(height: Space.lg),
        if (busy)
          Center(
            child: CircularProgressIndicator.adaptive(
              semanticsLabel: 'Connexion en cours',
            ),
          )
        else
          ClayButton(
            label: widget.failure != null ? 'Réessayer' : 'Se connecter',
            icon: compact ? null : Icons.arrow_forward_rounded,
            variant: ClayVariant.primary,
            expand: true,
            wrapLabel: true,
            onPressed: widget.session.offline ? widget.session.start : _submit,
          ),
        if (widget.session.offline)
          ClayButton(
            label: 'Oublier ce serveur',
            variant: ClayVariant.ghost,
            onPressed: () {
              _name.clear();
              _email.clear();
              _password.clear();
              widget.session.logout();
            },
          ),
      ],
    );
  }

  Widget _passwordField() {
    final obscure = _obscure;
    const label = 'le mot de passe';
    return ClayTextField(
      key: const Key('login_password'),
      controller: _password,
      focusNode: _passwordFocus,
      label: 'Mot de passe',
      icon: Icons.lock_outline_rounded,
      obscureText: obscure,
      keyboardType: TextInputType.visiblePassword,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: const [AutofillHints.password],
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submit(),
      onChanged: _changed,
      trailing: ClayIconButton(
        variant: ClayVariant.ghost,
        size: 48,
        tooltip: obscure ? 'Afficher $label' : 'Masquer $label',
        icon: obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded,
        onPressed: () => setState(() => _obscure = !_obscure),
      ),
    );
  }
}
