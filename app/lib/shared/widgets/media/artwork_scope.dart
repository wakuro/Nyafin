import 'package:flutter/widgets.dart';

class ArtworkScope extends InheritedWidget {
  const ArtworkScope({
    super.key,
    required this.server,
    required this.headers,
    required super.child,
  });
  final Uri? server;
  final Map<String, String>? headers;

  static Map<String, String>? headersFor(BuildContext context, String value) {
    final scope = context.dependOnInheritedWidgetOfExactType<ArtworkScope>();
    return scope?.server != null && url(context, value) != null
        ? scope!.headers
        : null;
  }

  static String? url(BuildContext context, String? value) {
    final scope = context.dependOnInheritedWidgetOfExactType<ArtworkScope>();
    if (value == null || scope?.server == null) return value;
    final url = Uri.tryParse(value);
    final base = scope!.server!;
    return url != null &&
            url.scheme == base.scheme &&
            url.hasAuthority &&
            url.origin == base.origin &&
            url.path.startsWith(base.path)
        ? value
        : null;
  }

  @override
  bool updateShouldNotify(ArtworkScope oldWidget) =>
      oldWidget.server != server || oldWidget.headers != headers;
}
