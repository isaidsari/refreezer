import 'package:material_ui/material_ui.dart';

import '../../translations.i18n.dart';
import '../../utils/countries.dart';

/// Searchable list of countries, returns the two letter code
Future<String?> showCountryDialog(BuildContext context, {String? selected}) =>
    showDialog<String>(
      context: context,
      builder: (context) => _CountryDialog(selected?.toUpperCase()),
    );

class _CountryDialog extends StatefulWidget {
  final String? selected;
  const _CountryDialog(this.selected);

  @override
  State<_CountryDialog> createState() => _CountryDialogState();
}

class _CountryDialogState extends State<_CountryDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final results = countries.entries
        .where(
          (c) =>
              c.value.toLowerCase().contains(query) ||
              c.key.toLowerCase() == query,
        )
        .toList();
    //Current country first, the list is long
    if (query.isEmpty) {
      final i = results.indexWhere((c) => c.key == widget.selected);
      if (i > 0) results.insert(0, results.removeAt(i));
    }

    return AlertDialog(
      title: Text('Select country'.i18n),
      contentPadding: const EdgeInsets.only(top: 16),
      content: SizedBox(
        width: 400,
        height: 480,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextField(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Search'.i18n,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: results.length,
                itemBuilder: (context, i) => ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  leading: Text(
                    countryFlag(results[i].key),
                    style: const TextStyle(fontSize: 24),
                  ),
                  title: Text(results[i].value),
                  selected: results[i].key == widget.selected,
                  trailing: Text(results[i].key),
                  onTap: () => Navigator.of(context).pop(results[i].key),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
