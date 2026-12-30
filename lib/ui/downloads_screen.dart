import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../api/download.dart';
import '../translations.i18n.dart';
import '../utils/file_utils.dart';
import 'elements.dart';
import 'theme/look.dart';
import 'widgets/cover.dart';
import 'widgets/page.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  _DownloadsScreenState createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  List<Download> downloads = [];
  StreamSubscription? _stateSubscription;

  //Sublists, split in one pass
  List<Download> downloading = [];
  List<Download> queued = [];
  List<Download> failed = [];
  List<Download> finished = [];

  void _split() {
    downloading = [];
    queued = [];
    failed = [];
    finished = [];
    for (Download d in downloads) {
      switch (d.state) {
        case DownloadState.DOWNLOADING:
        case DownloadState.POST:
          downloading.add(d);
          break;
        case DownloadState.NONE:
          queued.add(d);
          break;
        case DownloadState.ERROR:
        case DownloadState.DEEZER_ERROR:
          failed.add(d);
          break;
        case DownloadState.DONE:
          finished.add(d);
          break;
        default:
          break;
      }
    }
  }

  Future _load() async {
    //Load downloads
    List<Download> d = await downloadManager.getDownloads();
    if (!mounted) return;
    setState(() {
      downloads = d;
      _split();
    });
  }

  //Remove from the list right away, the service removes them asynchronously,
  //reloading immediately could still return them (and reloading a long list is slow)
  void _removeLocal(bool Function(Download d) test) {
    setState(() {
      downloads.removeWhere(test);
      _split();
    });
  }

  Future _removeByStates(List<DownloadState> states) async {
    _removeLocal((d) => states.contains(d.state));
    for (DownloadState state in states) {
      await downloadManager.removeDownloads(state);
    }
  }

  @override
  void initState() {
    _load();

    //Subscribe to state update
    _stateSubscription = downloadManager.serviceEvents.stream.listen((e) {
      //State change = update
      if (e['action'] == 'onStateChange') {
        setState(() => downloadManager.running = downloadManager.running);
      }
      //Progress change
      if (e['action'] == 'onProgress') {
        setState(() {
          for (Map su in e['data']) {
            downloads
                .firstWhere((d) => d.id == su['id'], orElse: () => Download())
                .updateFromJson(su);
          }
          _split();
        });
      }
    });

    super.initState();
  }

  @override
  void dispose() {
    _stateSubscription?.cancel();
    _stateSubscription = null;
    super.dispose();
  }

  Widget _header(String title, int count, {required Widget action}) =>
      SectionTitle('$title  $count', trailing: action);

  Widget _clear(String label, List<DownloadState> states) =>
      TextButton(onPressed: () => _removeByStates(states), child: Text(label));

  Widget _tile(Download d) => DownloadTile(
    d,
    key: ValueKey(d.id),
    updateCallback: () => _removeLocal((x) => x.id == d.id),
  );

  void _startStop() {
    setState(() {
      if (downloadManager.running) {
        downloadManager.stop();
      } else {
        downloadManager.start();
      }
    });
  }

  Widget _state(BuildContext context) {
    final c = context.colors;
    final running = downloadManager.running;
    final waiting = downloading.length + queued.length;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        context.look.margin - 6,
        4,
        context.look.margin - 6,
        0,
      ),
      child: Material(
        color: c.secondaryContainer,
        shape: rounded(context.look.groupRadius),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$waiting',
                      style: context.texts.headlineMedium!.copyWith(
                        color: c.onSecondaryContainer,
                      ),
                    ),
                    Text(
                      'Queued'.i18n,
                      style: context.texts.bodySmall!.copyWith(
                        color: c.onSecondaryContainer.withValues(alpha: .8),
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: _startStop,
                icon: Icon(
                  running ? Icons.stop_rounded : Icons.play_arrow_rounded,
                ),
                label: Text(running ? 'Stop'.i18n : 'Start'.i18n),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    //Flat list of item builders, ListView.builder only builds the visible ones
    List<Widget Function()> items = [
      () => _state(context),
      if (downloading.isNotEmpty) () => const SizedBox(height: 14),
      for (Download d in downloading) () => _tile(d),

      //Queued
      if (queued.isNotEmpty)
        () => _header(
          'Queued'.i18n,
          queued.length,
          action: _clear('Clear'.i18n, [DownloadState.NONE]),
        ),
      for (Download d in queued) () => _tile(d),

      //Failed
      if (failed.isNotEmpty)
        () => _header(
          'Failed'.i18n,
          failed.length,
          action: _clear('Clear'.i18n, [
            DownloadState.ERROR,
            DownloadState.DEEZER_ERROR,
          ]),
        ),
      for (Download d in failed) () => _tile(d),
      //Restart failed
      if (failed.isNotEmpty)
        () => ListTile(
          title: Text(
            'Restart failed downloads'.i18n,
            style: context.texts.labelLarge!.copyWith(
              color: context.colors.primary,
            ),
          ),
          leading: SizedBox(
            width: context.look.tileCover + 4,
            child: Icon(Icons.refresh_rounded, color: context.colors.primary),
          ),
          onTap: () async {
            await downloadManager.retryDownloads();
            await _load();
          },
        ),

      //Finished
      if (finished.isNotEmpty)
        () => _header(
          'Done'.i18n,
          finished.length,
          action: _clear('Clear'.i18n, [DownloadState.DONE]),
        ),
      for (Download d in finished) () => _tile(d),
    ];

    return Scaffold(
      appBar: FreezerAppBar(
        'Downloads'.i18n,
        actions: [
          IconButton(
            icon: Icon(
              Icons.delete_sweep_rounded,
              semanticLabel: 'Clear all'.i18n,
            ),
            onPressed: () => _removeByStates([
              DownloadState.ERROR,
              DownloadState.DEEZER_ERROR,
              DownloadState.DONE,
              DownloadState.NONE,
            ]),
          ),
        ],
      ),
      body: SideSafe(
        child: ListView.builder(
          padding: EdgeInsets.only(bottom: BottomGap.of(context)),
          itemCount: items.length,
          itemBuilder: (context, i) => items[i](),
        ),
      ),
    );
  }
}

class DownloadTile extends StatelessWidget {
  final Download download;
  final Function updateCallback;
  const DownloadTile(this.download, {super.key, required this.updateCallback});

  String subtitle() {
    String out = '';

    if (download.state != DownloadState.DOWNLOADING &&
        download.state != DownloadState.POST) {
      //Download type
      if (download.private ?? false) {
        out += 'Offline'.i18n;
      } else {
        out += 'External'.i18n;
      }
      out += ' · ';
    }

    if (download.state == DownloadState.POST) {
      return 'Post processing...'.i18n;
    }

    //Quality
    if (download.quality == 9) out += 'FLAC';
    if (download.quality == 3) out += 'MP3 320kbps';
    if (download.quality == 1) out += 'MP3 128kbps';

    //Downloading show progress
    if (download.state == DownloadState.DOWNLOADING) {
      out +=
          ' · ${filesize(download.received, 2)} / ${filesize(download.filesize, 2)}';
    }

    return out;
  }

  Future onClick(BuildContext context) async {
    if (download.state != DownloadState.DOWNLOADING &&
        download.state != DownloadState.POST) {
      showDialog(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: Text('Delete'.i18n),
            content: Text(
              'Are you sure you want to delete this download?'.i18n,
            ),
            actions: [
              TextButton(
                child: Text('Cancel'.i18n),
                onPressed: () => Navigator.of(context).pop(),
              ),
              TextButton(
                child: Text('Delete'.i18n),
                onPressed: () async {
                  await downloadManager.removeDownload(download.id!);
                  updateCallback();
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
            ],
          );
        },
      );
    }
  }

  //Trailing icon with state
  Widget? trailing(BuildContext context) {
    final c = context.colors;
    switch (download.state) {
      case DownloadState.NONE:
        return const Icon(Icons.schedule_rounded);
      case DownloadState.DOWNLOADING:
        final size = download.filesize ?? 0;
        if (size <= 0) return null;
        final percent = (download.received ?? 0) / size * 100;
        return Text(
          '${percent.clamp(0, 100).round()}%',
          style: context.texts.labelLarge!.copyWith(color: c.primary),
        );
      case DownloadState.POST:
        return const Icon(Icons.auto_fix_high_rounded);
      case DownloadState.DONE:
        return Icon(Icons.check_circle_rounded, color: c.primary);
      case DownloadState.DEEZER_ERROR:
        return Icon(Icons.block_rounded, color: c.error);
      case DownloadState.ERROR:
        return Icon(Icons.error_rounded, color: c.error);
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final active =
        download.state == DownloadState.DOWNLOADING ||
        download.state == DownloadState.POST;
    return ListTile(
      minTileHeight: 72,
      title: Text(
        download.title ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      leading: Cover(download.image, size: context.look.tileCover + 4),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(subtitle(), maxLines: 1, overflow: TextOverflow.ellipsis),
          if (active)
            Padding(
              padding: const EdgeInsets.only(top: 7, bottom: 2),
              child: LinearProgressIndicator(
                value: download.state == DownloadState.DOWNLOADING
                    ? download.progress
                    : null,
              ),
            ),
        ],
      ),
      trailing: trailing(context),
      onTap: active ? null : () => onClick(context),
    );
  }
}

class DownloadLogViewer extends StatefulWidget {
  const DownloadLogViewer({super.key});

  @override
  _DownloadLogViewerState createState() => _DownloadLogViewerState();
}

class _DownloadLogViewerState extends State<DownloadLogViewer> {
  List<String> data = [];

  //Load log from file
  Future _load() async {
    String path = p.join(
      (await getExternalStorageDirectory())!.path,
      'download.log',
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
    if (line.startsWith('E:')) return Colors.red;
    if (line.startsWith('W:')) return Colors.orange[600];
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
      appBar: FreezerAppBar('Download Log'.i18n),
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
