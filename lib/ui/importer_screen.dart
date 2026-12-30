import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:logging/logging.dart';
import 'package:spotify/spotify.dart' as spotify;
import 'package:url_launcher/url_launcher_string.dart';

import '../api/importer.dart';
import '../api/spotify.dart';
import '../settings.dart';
import '../translations.i18n.dart';
import '../ui/elements.dart';
import '../ui/menu.dart';
import 'theme/look.dart';
import 'widgets/cover.dart';
import 'widgets/group.dart';
import 'widgets/page.dart';
import 'widgets/states.dart';

/// Field for the link of a playlist, with the button that loads it
class _UrlField extends StatelessWidget {
  final ValueChanged<String> onChanged;
  final VoidCallback onLoad;
  final bool loading;
  const _UrlField({
    required this.onChanged,
    required this.onLoad,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) => TextField(
    onChanged: onChanged,
    onSubmitted: (_) => onLoad(),
    keyboardType: TextInputType.url,
    textInputAction: TextInputAction.go,
    decoration: InputDecoration(
      hintText: 'URL'.i18n,
      prefixIcon: const Icon(Icons.link_rounded),
      suffixIcon: loading
          ? const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
            )
          : IconButton(
              icon: Icon(
                Icons.arrow_forward_rounded,
                semanticLabel: 'Search'.i18n,
              ),
              onPressed: onLoad,
            ),
    ),
  );
}

Widget _playlistTile(
  String title,
  String subtitle,
  String? image, {
  VoidCallback? onTap,
}) => ListTile(
  minTileHeight: 72,
  title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
  subtitle: subtitle.isEmpty
      ? null
      : Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
  leading: Cover(image, size: 52),
  onTap: onTap,
);

class SpotifyImporterV1 extends StatefulWidget {
  const SpotifyImporterV1({super.key});

  @override
  _SpotifyImporterV1State createState() => _SpotifyImporterV1State();
}

class _SpotifyImporterV1State extends State<SpotifyImporterV1> {
  String _url = '';
  bool _error = false;
  bool _loading = false;
  SpotifyPlaylist? _data;

  //Load URL
  Future _load() async {
    setState(() {
      _error = false;
      _loading = true;
    });
    try {
      String uri = await SpotifyScrapper.resolveUrl(_url);

      //Error/NonPlaylist
      if (uri.split(':')[1] != 'playlist') {
        throw Exception();
      }
      //Load
      SpotifyPlaylist data = await SpotifyScrapper.playlist(uri);
      setState(() => _data = data);
      return;
    } catch (e, st) {
      if (kDebugMode) {
        print('$e, $st');
      }
      setState(() {
        _error = true;
        _loading = false;
      });
      return;
    }
  }

  //Start importing
  Future _start() async {
    if (_data != null) {
      List<ImporterTrack>? tracks = _data!.toImporter();
      await importer.start(_data!.name!, _data!.description, tracks);
    }
  }

  @override
  Widget build(BuildContext context) {
    final margin = EdgeInsets.symmetric(horizontal: context.look.margin);
    return GroupPage(
      appBar: FreezerAppBar('Importer'.i18n),
      children: <Widget>[
        Group(
          children: [
            ListTile(
              title: Text(
                'Currently supporting only Spotify, with 100 tracks limit'.i18n,
              ),
              subtitle: Text('Due to API limitations'.i18n),
              leading: const LeadingIcon(Icons.info_rounded),
            ),
          ],
        ),
        SectionTitle('Enter your playlist link below'.i18n, top: 0),
        Padding(
          padding: margin,
          child: _UrlField(
            onChanged: (s) => _url = s,
            onLoad: _load,
            loading: _data == null && _loading,
          ),
        ),
        const SizedBox(height: 16),
        if (_error)
          ListTile(
            title: Text('Error loading URL!'.i18n),
            leading: Icon(Icons.error_rounded, color: context.colors.error),
          ),
        //Playlist
        if (_data != null) ...[
          Group(
            children: [
              _playlistTile(
                _data!.name!,
                (_data!.description ?? '') == ''
                    ? tracksCount(_data!.tracks?.length ?? 0)
                    : _data!.description!,
                _data!.image,
              ),
              const ImporterSettings(),
            ],
          ),
          Padding(
            padding: margin,
            child: FilledButton(
              child: Text('Start import'.i18n),
              onPressed: () async {
                await _start();
                if (context.mounted) {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (context) => const ImporterStatusScreen(),
                    ),
                  );
                }
              },
            ),
          ),
        ],
      ],
    );
  }
}

class ImporterSettings extends StatefulWidget {
  const ImporterSettings({super.key});

  @override
  _ImporterSettingsState createState() => _ImporterSettingsState();
}

class _ImporterSettingsState extends State<ImporterSettings> {
  @override
  Widget build(BuildContext context) {
    return SwitchRow(
      'Download imported tracks'.i18n,
      icon: Icons.download_rounded,
      value: importer.download,
      onChanged: (v) => setState(() => importer.download = v),
    );
  }
}

class ImporterStatusScreen extends StatefulWidget {
  const ImporterStatusScreen({super.key});

  @override
  _ImporterStatusScreenState createState() => _ImporterStatusScreenState();
}

class _ImporterStatusScreenState extends State<ImporterStatusScreen> {
  bool _done = false;
  late StreamSubscription _subscription;

  @override
  void initState() {
    //If import done mark as not done, to prevent double routing
    if (importer.done) {
      _done = true;
      importer.done = false;
    }

    //Update
    _subscription = importer.updateStream.listen((event) {
      setState(() {
        //Unset done so this page doesn't reopen
        if (importer.done) {
          _done = true;
          importer.done = false;
        }
      });
    });

    super.initState();
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  Widget _count(BuildContext context, IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      Icon(icon, size: 22, color: context.colors.onSurfaceVariant),
      Text(text, style: context.texts.titleLarge),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final total = importer.tracks.length;
    final finished = importer.ok + importer.error;
    return Scaffold(
      appBar: FreezerAppBar(_done ? 'Importer'.i18n : 'Importing...'.i18n),
      body: SideSafe(
        child: ListView.builder(
          padding: EdgeInsets.only(bottom: BottomGap.of(context)),
          itemCount: total + 1,
          itemBuilder: (context, i) {
            if (i > 0) {
              final t = importer.tracks[i - 1];
              return ListTile(
                minTileHeight: 60,
                title: Text(
                  t.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  t.artists.join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: t.state.icon,
              );
            }

            // Progress
            return Group(
              children: [
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    spacing: 16,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _count(
                            context,
                            Icons.swap_vert_rounded,
                            '$finished/$total',
                          ),
                          _count(
                            context,
                            Icons.check_circle_rounded,
                            '${importer.ok}',
                          ),
                          _count(
                            context,
                            Icons.error_rounded,
                            '${importer.error}',
                          ),
                        ],
                      ),
                      if (!_done)
                        LinearProgressIndicator(
                          value: finished == 0 ? null : finished / total,
                        )
                      else
                        FilledButton.tonal(
                          child: Text('Playlist menu'.i18n),
                          onPressed: () => MenuSheet().defaultPlaylistMenu(
                            importer.playlist!,
                            context: context,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class SpotifyImporterV2 extends StatefulWidget {
  const SpotifyImporterV2({super.key});

  @override
  _SpotifyImporterV2State createState() => _SpotifyImporterV2State();
}

class _SpotifyImporterV2State extends State<SpotifyImporterV2> {
  bool _authorizing = false;
  String? _clientId;
  String? _clientSecret;
  final TextEditingController _idController = TextEditingController();
  final TextEditingController _secretController = TextEditingController();
  late SpotifyAPIWrapper spotify;

  //Spotify authorization flow
  Future _authorize() async {
    setState(() => _authorizing = true);
    spotify = SpotifyAPIWrapper();
    await spotify.authorize(_clientId ?? '', _clientSecret ?? '');
    //Save credentials
    settings.spotifyClientId = _clientId;
    settings.spotifyClientSecret = _clientSecret;
    await settings.save();
    setState(() => _authorizing = false);
    //Redirect
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => SpotifyImporterV2Main(spotify)),
      );
    }
  }

  @override
  void initState() {
    _clientId = settings.spotifyClientId;
    _clientSecret = settings.spotifyClientSecret;
    _idController.text = _clientId ?? '';
    _secretController.text = _clientSecret ?? '';

    //Try saved
    spotify = SpotifyAPIWrapper();
    spotify.trySaved().then((r) {
      if (r) {
        if (mounted) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (context) => SpotifyImporterV2Main(spotify),
            ),
          );
        }
      }
    });

    super.initState();
  }

  @override
  void dispose() {
    //Stop server
    spotify.cancelAuthorize();
    _idController.dispose();
    _secretController.dispose();

    super.dispose();
  }

  Widget _step(BuildContext context, String text, Widget button) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Text(text, style: context.texts.bodyLarge),
        button,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final margin = context.look.margin;
    return GroupPage(
      appBar: FreezerAppBar('Spotify Importer v2'.i18n),
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(margin, 4, margin, 16),
          child: Text(
            'This importer requires Spotify Client ID and Client Secret. To obtain them:'
                .i18n,
            style: context.texts.bodyLarge,
          ),
        ),
        Group(
          children: [
            _step(
              context,
              '1. Go to: developer.spotify.com/dashboard and create an app.'
                  .i18n,
              FilledButton.tonalIcon(
                icon: const Icon(Icons.open_in_new_rounded),
                label: Text('Open in Browser'.i18n),
                onPressed: () =>
                    launchUrlString('https://developer.spotify.com/dashboard'),
              ),
            ),
          ],
        ),
        Group(
          children: [
            _step(
              context,
              '2. In the app you just created go to settings, and set the Redirect URL to: '
                      .i18n +
                  'http://localhost:42069',
              FilledButton.tonalIcon(
                icon: const Icon(Icons.copy_rounded),
                label: Text('Copy the Redirect URL'.i18n),
                onPressed: () async {
                  await Clipboard.setData(
                    const ClipboardData(text: 'http://localhost:42069'),
                  );
                  Fluttertoast.showToast(
                    msg: 'Copied'.i18n,
                    gravity: ToastGravity.BOTTOM,
                    toastLength: Toast.LENGTH_SHORT,
                  );
                },
              ),
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: margin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              TextField(
                controller: _idController,
                decoration: InputDecoration(labelText: 'Client ID'.i18n),
                onChanged: (v) => _clientId = v,
              ),
              TextField(
                controller: _secretController,
                obscureText: true,
                decoration: InputDecoration(labelText: 'Client Secret'.i18n),
                onChanged: (v) => _clientSecret = v,
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                ),
                onPressed: (!_authorizing) ? () => _authorize() : null,
                child: Text('Authorize'.i18n),
              ),
              if (_authorizing) const LinearProgressIndicator(),
            ],
          ),
        ),
      ],
    );
  }
}

class SpotifyImporterV2Main extends StatefulWidget {
  final SpotifyAPIWrapper spotify;
  const SpotifyImporterV2Main(this.spotify, {super.key});

  @override
  _SpotifyImporterV2MainState createState() => _SpotifyImporterV2MainState();
}

class _SpotifyImporterV2MainState extends State<SpotifyImporterV2Main> {
  String? _url;
  bool _urlLoading = false;
  spotify.Playlist? _urlPlaylist;
  bool _playlistsLoading = true;
  List<spotify.PlaylistSimple> _playlists = [];

  @override
  void initState() {
    _loadPlaylists();
    super.initState();
  }

  //Load playlists
  Future _loadPlaylists() async {
    try {
      _playlists = List.from(
        await widget.spotify.spotify.me.playlists.saved().all(),
      );
    } catch (e, st) {
      Logger.root.severe('Error loading Spotify playlists', e, st);
    }
    if (mounted) setState(() => _playlistsLoading = false);
  }

  Future _loadUrl() async {
    setState(() => _urlLoading = true);
    //Resolve URL
    try {
      String uri = await SpotifyScrapper.resolveUrl(_url ?? '');
      //Error/NonPlaylist
      if (uri.split(':')[1] != 'playlist') {
        throw Exception();
      }
      //Get playlist
      spotify.Playlist playlist = await widget.spotify.spotify.playlists.get(
        uri.split(':')[2],
      );
      setState(() {
        _urlLoading = false;
        _urlPlaylist = playlist;
      });
    } catch (e) {
      Fluttertoast.showToast(
        msg: 'Invalid/Unsupported URL'.i18n,
        gravity: ToastGravity.BOTTOM,
        toastLength: Toast.LENGTH_SHORT,
      );
      setState(() => _urlLoading = false);
      return;
    }
  }

  Future _startImport(String title, String description, String id) async {
    //Show loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text('Please wait...'.i18n),
          content: const Loading(compact: true),
        ),
      ),
    );

    try {
      //Fetch entire playlist
      var pages = widget.spotify.spotify.playlists.getPlaylistTracks(id);
      var all = (await pages.all())
          .map((t) => t.track)
          .whereType<spotify.Track>()
          .where((t) => t.name != null);
      //Map to importer track
      List<ImporterTrack> tracks = all
          .map(
            (t) => ImporterTrack(
              t.name!,
              (t.artists ?? []).map((a) => a.name ?? '').toList(),
              isrc: t.externalIds?.isrc,
            ),
          )
          .toList();
      await importer.start(title, description, tracks);
      //Route
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const ImporterStatusScreen()),
        );
      }
    } catch (e) {
      Fluttertoast.showToast(
        msg: e.toString(),
        gravity: ToastGravity.BOTTOM,
        toastLength: Toast.LENGTH_SHORT,
      );
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final playlist = _urlPlaylist;
    return GroupPage(
      appBar: FreezerAppBar('Spotify Importer v2'.i18n),
      children: [
        Group(
          children: [
            ListTile(
              leading: const LeadingIcon(Icons.person_rounded),
              title: Text(
                'Logged in as: '.i18n + (widget.spotify.me.displayName ?? ''),
              ),
            ),
            const ImporterSettings(),
          ],
        ),
        SectionTitle('Import playlists by URL'.i18n, top: 0),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.look.margin),
          child: _UrlField(
            onChanged: (v) => _url = v,
            onLoad: _loadUrl,
            loading: _urlLoading,
          ),
        ),
        if (playlist != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Group(
              children: [
                _playlistTile(
                  playlist.name ?? '',
                  playlist.description ?? '',
                  playlist.images?.firstOrNull?.url,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: Text('Import'.i18n),
                    onPressed: () => _startImport(
                      playlist.name!,
                      playlist.description ?? '',
                      playlist.id!,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // Playlists
        SectionTitle('Playlists'.i18n),
        if (_playlistsLoading) const Loading(),
        for (final p in _playlists)
          _playlistTile(
            p.name ?? '',
            p.owner?.displayName ?? '',
            p.images?.firstOrNull?.url,
            onTap: () => _startImport(p.name!, '', p.id!),
          ),
      ],
    );
  }
}
