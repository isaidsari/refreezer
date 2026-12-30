import 'package:material_ui/material_ui.dart';

import '../../api/cache.dart';
import '../../api/definitions.dart';
import '../../translations.i18n.dart';
import '../theme/look.dart';

String sortName(SortType type) => switch (type) {
  SortType.DEFAULT => 'Default'.i18n,
  SortType.ALPHABETIC => 'Alphabetic'.i18n,
  SortType.ARTIST => 'Artist'.i18n,
  SortType.ALBUM => 'Album'.i18n,
  SortType.DATE_ADDED => 'Date added'.i18n,
  SortType.RELEASE_DATE => 'Release date'.i18n,
  SortType.POPULARITY => 'Popularity'.i18n,
  SortType.USER => 'User'.i18n,
  SortType.TRACK_COUNT => 'Track count'.i18n,
};

/// Remember how a list is sorted
Future<void> saveSorting(Sorting sort) async {
  final index = Sorting.index(sort.sourceType!, id: sort.id);
  if (index == null) {
    cache.sorts.add(sort);
  } else {
    cache.sorts[index] = sort;
  }
  await cache.save();
}

/// How the list is sorted, tap to pick another way or to turn it around
class SortBar extends StatelessWidget {
  final Sorting sort;
  final List<SortType> types;
  final ValueChanged<SortType> onType;
  final VoidCallback onReverse;
  final Widget? leading;

  const SortBar({
    super.key,
    required this.sort,
    required this.types,
    required this.onType,
    required this.onReverse,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final margin = context.look.margin;
    return Padding(
      padding: EdgeInsets.fromLTRB(margin, 0, margin - 12, 4),
      child: Row(
        children: [
          Expanded(child: leading ?? const SizedBox.shrink()),
          PopupMenuButton<SortType>(
            tooltip: 'Sort'.i18n,
            initialValue: sort.type,
            onSelected: onType,
            borderRadius: BorderRadius.circular(20),
            itemBuilder: (context) => [
              for (final type in types)
                PopupMenuItem(
                  value: type,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 30,
                        child: type == sort.type
                            ? Icon(
                                Icons.check_rounded,
                                size: 20,
                                color: c.primary,
                              )
                            : null,
                      ),
                      Text(sortName(type)),
                    ],
                  ),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.sort_rounded,
                    size: 20,
                    color: c.onSurfaceVariant,
                    semanticLabel: 'Sort'.i18n,
                  ),
                  const SizedBox(width: 8),
                  Text(sortName(sort.type), style: context.texts.labelMedium),
                ],
              ),
            ),
          ),
          IconButton(
            iconSize: 20,
            icon: AnimatedRotation(
              turns: (sort.reverse) ? .5 : 0,
              duration: const Duration(milliseconds: 200),
              child: Icon(
                Icons.arrow_downward_rounded,
                color: sort.reverse ? c.primary : c.onSurfaceVariant,
                semanticLabel: sort.reverse
                    ? 'Sort descending'.i18n
                    : 'Sort ascending'.i18n,
              ),
            ),
            onPressed: onReverse,
          ),
        ],
      ),
    );
  }
}
