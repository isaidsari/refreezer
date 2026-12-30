import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../translations.i18n.dart';
import 'elements.dart';
import 'theme/look.dart';
import 'widgets/page.dart';

class ApplicationLogViewer extends StatefulWidget {
  const ApplicationLogViewer({super.key});

  @override
  _ApplicationLogViewerState createState() => _ApplicationLogViewerState();
}

class _ApplicationLogViewerState extends State<ApplicationLogViewer> {
  List<String> data = [];

  //Load log from file
  Future _load() async {
    String path = p.join(
      (await getExternalStorageDirectory())!.path,
      'refreezer.log',
    );
    File file = File(path);
    if (await file.exists()) {
      String d = await file.readAsString();
      setState(() {
        data = d.replaceAll('\r', '').split('\n');
      });
    }
  }

  //Get color by log type
  Color? color(String line) {
    if (line.startsWith('[log] SEVERE:')) return Colors.red;
    if (line.startsWith('[log] WARNING:')) return Colors.orange[600];
    return null;
  }

  @override
  void initState() {
    _load();
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: FreezerAppBar('Application Log'.i18n),
      body: SideSafe(
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(16, 4, 16, BottomGap.of(context)),
          itemCount: data.length,
          itemBuilder: (context, i) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              data[i],
              style: context.texts.bodySmall!.copyWith(color: color(data[i])),
            ),
          ),
        ),
      ),
    );
  }
}
