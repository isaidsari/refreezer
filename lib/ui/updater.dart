import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../api/cache.dart';
import '../api/download.dart';
import '../translations.i18n.dart';
import '../ui/elements.dart';
import '../ui/error.dart';
import '../utils/version.dart';
import 'theme/look.dart';
import 'widgets/page.dart';
import 'widgets/states.dart';

class UpdaterScreen extends StatefulWidget {
  const UpdaterScreen({super.key});

  @override
  _UpdaterScreenState createState() => _UpdaterScreenState();
}

class _UpdaterScreenState extends State<UpdaterScreen> {
  bool _loading = true;
  bool _error = false;
  ReFreezerLatest? _latestRelease;
  Version _currentVersion = Version.parse('0.0.0');
  String? _arch;
  double _progress = 0.0;
  bool _buttonEnabled = true;

  Future<bool> _hasInstallPackagesPermission() async {
    if (await Permission.requestInstallPackages.isDenied) {
      final status = await Permission.requestInstallPackages.request();
      if (status.isGranted) {
        return true;
      } else {
        return false;
      }
    }
    return true;
  }

  Future _load() async {
    // Load current version
    PackageInfo info = await PackageInfo.fromPlatform();
    String versionString = info.version;

    // Parse the version string
    setState(() {
      _currentVersion =
          Version.tryParse(versionString) ?? Version.parse('0.0.0');
    });

    //Get architecture
    _arch = await DownloadManager.platform.invokeMethod('arch');

    //Load from website
    try {
      ReFreezerLatest latestRelease = await ReFreezerLatest.fetch();
      setState(() {
        _latestRelease = latestRelease;
        _loading = false;
      });
    } catch (e, st) {
      Logger.root.severe('Failed to load latest release', e, st);
      if (mounted) {
        setState(() {
          _error = true;
          _loading = false;
        });
      }
    }
  }

  ReFreezerDownload? get _versionDownload {
    return _latestRelease?.downloads.firstWhereOrNull(
      (d) => d.architectures.any(
        (arch) => arch.toLowerCase() == _arch?.toLowerCase(),
      ),
    );
  }

  Future _download() async {
    if (!await _hasInstallPackagesPermission()) {
      Fluttertoast.showToast(
        msg: 'Permission denied, download canceled!'.i18n,
        toastLength: Toast.LENGTH_LONG,
        gravity: ToastGravity.BOTTOM,
      );
      setState(() {
        _progress = 0.0;
        _buttonEnabled = true;
      });
      return;
    }

    try {
      String? url = _versionDownload?.directUrl;
      if (url == null) {
        throw Exception('No compatible download available');
      }
      //Start request
      http.Client client = http.Client();
      http.StreamedResponse res = await client.send(
        http.Request('GET', Uri.parse(url)),
      );
      int? size = res.contentLength;
      //Open file
      String path = p.join(
        (await getExternalStorageDirectory())!.path,
        'update.apk',
      );
      File file = File(path);
      IOSink fileSink = file.openWrite();
      //Update progress
      Future.doWhile(() async {
        int received = await file.length();
        setState(() => _progress = received / size!.toInt());
        return received != size;
      });
      //Pipe
      await res.stream.pipe(fileSink);
      fileSink.close();

      OpenFilex.open(path);
      setState(() {
        _buttonEnabled = true;
        _progress = 0.0;
      });
    } catch (e) {
      Logger.root.severe('Failed to download latest release file', e);
      Fluttertoast.showToast(
        msg: 'Download failed!'.i18n,
        toastLength: Toast.LENGTH_LONG,
        gravity: ToastGravity.BOTTOM,
      );
      setState(() {
        _progress = 0.0;
        _buttonEnabled = true;
      });
    }
  }

  @override
  void initState() {
    _load();
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: FreezerAppBar('Updates'.i18n),
      body: SideSafe(child: _body(context)),
    );
  }

  Widget _body(BuildContext context) {
    if (_error) return const ErrorScreen();
    if (_loading) return const Loading();
    if (_latestRelease!.version <= _currentVersion) {
      return EmptyState(
        Icons.verified_rounded,
        'You are running latest version!'.i18n,
      );
    }

    final c = context.colors;
    final muted = context.texts.bodyMedium!.copyWith(color: c.onSurfaceVariant);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        context.look.margin,
        8,
        context.look.margin,
        BottomGap.of(context),
      ),
      children: [
        Text('New update available!'.i18n, style: context.texts.headlineSmall),
        const SizedBox(height: 4),
        Text('$_currentVersion → ${_latestRelease!.version}', style: muted),
        const SizedBox(height: 18),
        //Available download
        if (_versionDownload != null)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: _buttonEnabled
                ? () {
                    setState(() => _buttonEnabled = false);
                    _download();
                  }
                : null,
            icon: const Icon(Icons.download_rounded),
            label: Text('Download'.i18n + ' (${_versionDownload?.abi})'),
          )
        //Unsupported arch
        else
          Text(
            'Unsupported platform!'.i18n + ' $_arch',
            style: context.texts.titleMedium,
          ),
        if (!_buttonEnabled)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: LinearProgressIndicator(value: _progress),
          ),
        const SizedBox(height: 18),
        Material(
          color: c.surfaceContainerLow,
          shape: rounded(context.look.groupRadius),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: MarkdownBody(data: _latestRelease?.changelog ?? ''),
          ),
        ),
      ],
    );
  }
}

class ReFreezerLatest {
  final String versionString;
  final Version version;
  final String changelog;
  final List<ReFreezerDownload> downloads;

  static const Map<String, List<String>> abiMap = {
    'arm64-v8a': ['arm64', 'aarch64'],
    'armeabi-v7a': ['arm32', 'armhf', 'armv8l'],
    'x86_64': ['x86_64'],
  };

  ReFreezerLatest({
    required this.versionString,
    required this.changelog,
    required this.downloads,
  }) : version = Version.tryParse(versionString) ?? Version.parse('0.0.0');

  //Where this build comes from. An APK of another repository is signed with another key,
  //Android refuses to install it over this one
  static const String repository = String.fromEnvironment(
    'updateRepository',
    defaultValue: 'isaidsari/refreezer',
  );

  static Future<ReFreezerLatest> fetch({http.Client? client}) async {
    final uri = Uri.parse(
      'https://api.github.com/repos/$repository/releases/latest',
    );
    const headers = {'Accept': 'application/vnd.github.v3+json'};
    final http.Response res =
        await (client?.get(uri, headers: headers) ??
                http.get(uri, headers: headers))
            .timeout(const Duration(seconds: 30));

    //Nothing released yet
    if (res.statusCode == 404) {
      return ReFreezerLatest(
        versionString: '0.0.0',
        changelog: '',
        downloads: [],
      );
    }
    if (res.statusCode != 200) {
      throw Exception(
        'Failed to load latest version from Github API: ${res.statusCode} ${res.reasonPhrase}',
      );
    }

    Map<String, dynamic> data = jsonDecode(res.body);

    List<ReFreezerDownload> downloads = (data['assets'] as List)
        .map((asset) {
          String abi = abiMap.keys.firstWhere(
            (key) => asset['name'].contains(key),
            orElse: () => 'unknown',
          );
          return ReFreezerDownload(
            abi: abi,
            directUrl: asset['browser_download_url'],
          );
        })
        .where((download) => download.abi != 'unknown')
        .toList();

    return ReFreezerLatest(
      //Tags are often written with a v in front
      versionString: (data['tag_name'] as String).replaceFirst(
        RegExp('^v', caseSensitive: false),
        '',
      ),
      changelog: data['body'] ?? '',
      downloads: downloads,
    );
  }

  static Future<void> checkUpdate() async {
    final now = DateTime.now().millisecondsSinceEpoch;

    // Check every 24 hours
    if (now - (cache.lastUpdateCheck ?? 0) <=
        const Duration(hours: 24).inMilliseconds) {
      return;
    }
    cache.lastUpdateCheck = now;
    await cache.save();

    try {
      final latestVersion = await fetch();

      //Load current version
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion =
          Version.tryParse(packageInfo.version) ?? Version.parse('0.0.0');

      if (latestVersion.version <= currentVersion) return;

      //Get architecture
      String arch = await DownloadManager.platform.invokeMethod('arch');
      Logger.root.info(
        'Checking for updates to version $currentVersion on $arch',
      );

      if (!latestVersion.downloads.any(
        (download) => download.architectures.any(
          (architecture) => architecture.toLowerCase() == arch.toLowerCase(),
        ),
      )) {
        Logger.root.warning('No assets found for architecture $arch');
        return;
      }

      //Show notification
      FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
          FlutterLocalNotificationsPlugin();
      const AndroidInitializationSettings androidInitializationSettings =
          AndroidInitializationSettings('drawable/ic_logo');
      const InitializationSettings initializationSettings =
          InitializationSettings(
            android: androidInitializationSettings,
            iOS: null,
          );
      await flutterLocalNotificationsPlugin.initialize(
        settings: initializationSettings,
      );

      AndroidNotificationDetails androidNotificationDetails =
          AndroidNotificationDetails(
            'refreezerupdates',
            'ReFreezer Updates'.i18n,
            channelDescription: 'ReFreezer Updates'.i18n,
            importance: Importance.high,
            priority: Priority.high,
          );

      NotificationDetails notificationDetails = NotificationDetails(
        android: androidNotificationDetails,
        iOS: null,
      );

      await flutterLocalNotificationsPlugin.show(
        id: 0,
        title: 'New update available!'.i18n,
        body: 'Update to latest version in the settings.'.i18n,
        notificationDetails: notificationDetails,
      );
    } catch (e) {
      Logger.root.severe('Error checking for updates', e);
    }
  }
}

class ReFreezerDownload {
  final String abi;
  final String directUrl;
  final List<String> architectures;

  ReFreezerDownload({required this.abi, required this.directUrl})
    : architectures = ReFreezerLatest.abiMap[abi] ?? [abi];
}
