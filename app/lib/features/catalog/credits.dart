part of 'catalog_screen.dart';

class _Portrait extends StatelessWidget {
  const _Portrait(this.person, this.size);
  final Credit person;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: person.imageUrl == null
            ? ColoredBox(
                color: p.surfaceRaised,
                child: Center(
                  child: Text(
                    person.name.characters.take(1).toString().toUpperCase(),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: size * .4,
                      color: p.galleryAccent,
                    ),
                    textScaler: TextScaler.noScaling,
                  ),
                ),
              )
            : SmartImage(
                url: person.imageUrl,
                alignment: const Alignment(0, -.54),
                fallbackIcon: Icons.person_outline_rounded,
              ),
      ),
    );
  }
}

void _showCredit(
  BuildContext context,
  List<Credit> people,
  int index, {
  bool director = false,
}) {
  showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final person = people[index];
        final text = Theme.of(context).textTheme;
        return Dialog(
          backgroundColor: context.palette.surface,
          shape: const RoundedRectangleBorder(borderRadius: Radii.rLg),
          insetPadding: const EdgeInsets.all(Space.md),
          child: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                Space.md,
                Space.xs,
                Space.md,
                Space.lg,
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          director
                              ? 'Réalisation'
                              : person.voice
                              ? 'Doublage'
                              : 'Distribution',
                          style: text.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fermer',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  _Portrait(person, 136),
                  const SizedBox(height: Space.md),
                  Text(
                    person.name,
                    style: text.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  if (!director && person.role != null)
                    Text(
                      person.role!,
                      style: text.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                  if (people.length > 1)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          tooltip: 'Précédent',
                          onPressed: index == 0
                              ? null
                              : () => update(() => index--),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        Flexible(
                          child: Text(
                            '${index + 1} / ${people.length}',
                            style: text.labelMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Suivant',
                          onPressed: index == people.length - 1
                              ? null
                              : () => update(() => index++),
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _Directors extends StatelessWidget {
  const _Directors(this.people, {this.centered = false});
  final List<Credit> people;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Align(
        alignment: centered ? Alignment.center : Alignment.centerLeft,
        child: TextButton(
          onPressed: () => _showCredit(context, people, 0, director: true),
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Portrait(people.first, centered ? 32 : 40),
              const SizedBox(width: Space.xs),
              Flexible(
                child: Wrap(
                  spacing: Space.xs,
                  alignment: centered
                      ? WrapAlignment.center
                      : WrapAlignment.start,
                  children: [
                    Text('Réalisation', style: text.bodyMedium),
                    Text(
                      people.map((p) => p.name).join(', '),
                      style: text.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CastRail extends StatelessWidget {
  const _CastRail(
    this.people, {
    required this.portrait,
    required this.animated,
  });
  final List<Credit> people;
  final bool portrait, animated;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final voices = animated || people.any((p) => p.voice);
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final width = MediaQuery.sizeOf(context).width;
    final title = voices ? 'Personnages et voix' : 'Distribution';
    return Padding(
      padding: EdgeInsets.only(top: portrait ? Space.xs : Space.sm),
      child: HomeRail(
        title: title,
        trailing: IconButton(
          tooltip: 'Voir toute la distribution',
          onPressed: () => _showCredit(context, people, 0),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
        itemCount: people.length,
        itemWidth: portrait
            ? (width * .29).clamp(106, 144)
            : ((width - 2 * Space.gutter - 3 * Space.md) / 4).clamp(250, 368),
        itemHeight: portrait
            ? 90 + 52 * scale
            : (68 * scale).clamp(96, double.infinity),
        itemBuilder: (context, index) {
          final person = people[index];
          final role = person.role;
          final nameFirst = !voices || role == null;
          final secondary = nameFirst ? role : person.name;
          final label = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: portrait
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Text(
                nameFirst ? person.name : role,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: portrait ? 15 : 18,
                ),
              ),
              if (secondary != null) ...[
                const SizedBox(height: Space.xxs),
                Text(
                  secondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(
                    fontSize: portrait ? 12 : 14,
                  ),
                ),
              ],
            ],
          );
          final photo = _Portrait(person, portrait ? 68 : 84);
          return Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: Radii.rMd,
              onTap: () => _showCredit(context, people, index),
              child: portrait
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: Space.xs,
                      children: [photo, label],
                    )
                  : Row(
                      spacing: Space.md,
                      children: [
                        photo,
                        Expanded(child: label),
                      ],
                    ),
            ),
          );
        },
      ),
    );
  }
}
