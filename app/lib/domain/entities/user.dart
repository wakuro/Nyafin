class Preferences {
  static String preferredVersion(Iterable<String> langs) =>
      langs.where((lang) => lang == 'vf' || lang == 'vostfr').firstOrNull ??
      'vostfr';

  const Preferences({
    this.preferredLangs = const ['vostfr'],
    this.preferredResolutions = const ['1080p'],
    this.dataSaver = false,
  });

  final List<String> preferredLangs;
  final List<String> preferredResolutions;
  final bool dataSaver;
}
