class Preferences {
  static String preferredVersion(Iterable<String> langs) =>
      langs.where((lang) => lang == 'vf' || lang == 'vostfr').firstOrNull ??
      'vostfr';

  const Preferences({this.preferredLangs = const ['vostfr']});

  final List<String> preferredLangs;
}
