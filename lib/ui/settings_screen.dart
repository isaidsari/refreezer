import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:get_it/get_it.dart';
import 'package:i18n_extension/i18n_extension.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../api/cache.dart';
import '../api/deezer.dart';
import '../api/lastfm.dart';
import '../fonts/refreezer_icons.dart';
import '../main.dart';
import '../service/audio_service.dart';
import '../settings.dart';
import '../translations.i18n.dart';
import '../ui/downloads_screen.dart';
import '../ui/elements.dart';
import '../ui/error.dart';
import '../ui/home_screen.dart';
import '../ui/log_screen.dart';
import '../ui/updater.dart';
import '../utils/env.dart';
import '../utils/file_utils.dart';
import '../utils/native.dart';
import '../utils/navigator_keys.dart';
import 'theme/look.dart';
import 'widgets/buttons.dart';
import 'widgets/color_dialog.dart';
import 'widgets/country_dialog.dart';
import 'widgets/group.dart';
import 'widgets/page.dart';
import 'widgets/states.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  _SettingsScreenState createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? get _language {
    for (final l in languages) {
      if ('${l.locale}_${l.country}' == settings.language) return l.name;
    }
    return null;
  }

  Future _selectLanguage() async {
    final language = await showChoices<Language>(
      context,
      title: 'Select language'.i18n,
      choices: [for (final l in languages) (l, l.name)],
      selected: languages
          .where((l) => '${l.locale}_${l.country}' == settings.language)
          .firstOrNull,
    );
    if (language == null) return;
    I18n.of(customNavigatorKey.currentContext!).locale = Locale(
      language.locale,
      language.country,
    );
    if (mounted) {
      setState(
        () => settings.language = '${language.locale}_${language.country}',
      );
    }
    await settings.save();
  }

  @override
  Widget build(BuildContext context) {
    Widget page(String title, IconData icon, Color color, Widget page) =>
        LinkRow.page(
          title,
          leading: LeadingIcon(icon, color: color),
          onTap: () => openPage(context, page),
        );

    return GroupPage(
      appBar: FreezerAppBar('Settings'.i18n),
      children: [
        Group(
          children: [
            page(
              'General'.i18n,
              Icons.tune_rounded,
              const Color(0xffeca704),
              const GeneralSettings(),
            ),
            page(
              'Appearance'.i18n,
              Icons.palette_rounded,
              const Color(0xff9a6be0),
              const AppearanceSettings(),
            ),
            //Language select
            LinkRow.page(
              'Language'.i18n,
              subtitle: _language,
              leading: const LeadingIcon(
                Icons.translate_rounded,
                color: Color(0xff12a892),
              ),
              onTap: _selectLanguage,
            ),
          ],
        ),
        Group(
          children: [
            page(
              'Quality'.i18n,
              Icons.graphic_eq_rounded,
              const Color(0xff5b74e0),
              const QualitySettings(),
            ),
            page(
              'Download Settings'.i18n,
              Icons.download_rounded,
              const Color(0xffe0528a),
              const DownloadsSettings(),
            ),
            page(
              'Deezer'.i18n,
              Icons.equalizer_rounded,
              const Color(0xff1b9bd6),
              const DeezerSettings(),
            ),
          ],
        ),
        Group(
          children: [
            page(
              'Updates'.i18n,
              Icons.system_update_rounded,
              const Color(0xff2ba766),
              const UpdaterScreen(),
            ),
            page(
              'About'.i18n,
              Icons.info_rounded,
              const Color(0xff8d8d95),
              const CreditsScreen(),
            ),
          ],
        ),
      ],
    );
  }
}

class AppearanceSettings extends StatefulWidget {
  const AppearanceSettings({super.key});

  @override
  _AppearanceSettingsState createState() => _AppearanceSettingsState();
}

class _AppearanceSettingsState extends State<AppearanceSettings> {
  List<(Themes, String)> get _themes => [
    (Themes.Light, 'Light'.i18n),
    (Themes.Dark, 'Dark'.i18n),
    (Themes.Black, 'Black (AMOLED)'.i18n),
    (Themes.Deezer, 'Deezer (Dark)'.i18n),
  ];

  Future _selectTheme() async {
    final theme = await showChoices(
      context,
      title: 'Select theme'.i18n,
      choices: _themes,
      selected: settings.theme,
    );
    if (theme == null || !mounted) return;
    setState(() => settings.theme = theme);
    settings.save();
    updateTheme();
  }

  Future _selectColor() async {
    final color = await showColorDialog(
      context,
      title: 'Primary color'.i18n,
      selected: settings.primaryColor,
      colors: const [
        ...Colors.primaries,
        //Logo colors
        Color(0xffeca704),
        Color(0xffbe3266),
        Color(0xff4b2e7e),
        Color(0xff384697),
        Color(0xff0880b5),
        Color(0xff009a85),
        Color(0xff2ba766),
      ],
    );
    if (color == null || !mounted) return;
    setState(() => settings.primaryColor = color);
    await settings.save();
    updateTheme();
  }

  Future _selectDisplayMode() async {
    final modes = await FlutterDisplayMode.supported;
    if (!mounted) return;
    final mode = await showChoices<int>(
      context,
      title: 'Display mode'.i18n,
      selected: settings.displayMode,
      choices: [for (final (i, mode) in modes.indexed) (i, mode.toString())],
    );
    if (mode == null) return;
    settings.displayMode = mode;
    await settings.save();
    await FlutterDisplayMode.setPreferredMode(modes[mode]);
  }

  @override
  Widget build(BuildContext context) {
    return GroupPage(
      appBar: FreezerAppBar('Appearance'.i18n),
      children: [
        Group(
          children: [
            LinkRow(
              'Theme'.i18n,
              subtitle: _themes.firstWhere((t) => t.$1 == settings.theme).$2,
              icon: Icons.contrast_rounded,
              onTap: _selectTheme,
            ),
            SwitchRow(
              'Use system theme'.i18n,
              icon: Icons.phone_android_rounded,
              value: settings.useSystemTheme,
              onChanged: (v) async {
                setState(() => settings.useSystemTheme = v);
                updateTheme();
                await settings.save();
              },
            ),
            SwitchRow(
              'Use album art primary color'.i18n,
              subtitle: 'Colors follow the cover of the playing track'.i18n,
              icon: Icons.colorize_rounded,
              value: settings.coverColors,
              onChanged: (v) async {
                setState(() => settings.coverColors = v);
                updateTheme();
                await settings.save();
              },
            ),
            LinkRow(
              'Primary color'.i18n,
              icon: Icons.format_paint_rounded,
              trailing: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: settings.primaryColor,
                  shape: BoxShape.circle,
                ),
              ),
              onTap: _selectColor,
            ),
          ],
        ),
        Group(
          children: [
            SwitchRow(
              'Blur player background'.i18n,
              subtitle: 'Might have impact on performance'.i18n,
              icon: Icons.blur_on_rounded,
              value: settings.blurPlayerBackground,
              onChanged: (v) async {
                setState(() => settings.blurPlayerBackground = v);
                await settings.save();
              },
            ),
            SwitchRow(
              'Player gradient background'.i18n,
              icon: Icons.gradient_rounded,
              value: settings.colorGradientBackground,
              onChanged: (v) async {
                setState(() => settings.colorGradientBackground = v);
                await settings.save();
              },
            ),
            //The visualizer doesn't work yet, it stays off
            SwitchRow(
              'Visualizer'.i18n,
              subtitle: 'Show visualizers on lyrics page. WARNING: Requires microphone permission!'
                  .i18n,
              icon: Icons.equalizer_rounded,
              value: settings.lyricsVisualizer,
              onChanged: _visualizer ? _setVisualizer : null,
            ),
          ],
        ),
        Group(
          children: [
            LinkRow(
              'App icon'.i18n,
              subtitle: settings.appIcon ?? 'DefaultIcon',
              icon: Icons.apps_rounded,
              onTap: () {
                showDialog(
                  context: context,
                  builder: (dialog) => IconSelector(() {
                    setState(() {});
                    Navigator.of(dialog).pop();
                  }),
                );
              },
            ),
            LinkRow(
              'Font'.i18n,
              subtitle: settings.font,
              icon: Icons.text_fields_rounded,
              onTap: () {
                showDialog(
                  context: context,
                  builder: (dialog) =>
                      FontSelector(() => Navigator.of(dialog).pop()),
                );
              },
            ),
            //Display mode
            LinkRow(
              'Change display mode'.i18n,
              subtitle: 'Enable high refresh rates'.i18n,
              icon: Icons.speed_rounded,
              onTap: _selectDisplayMode,
            ),
          ],
        ),
      ],
    );
  }

  static const bool _visualizer = false;

  Future _setVisualizer(bool v) async {
    if (await Permission.microphone.request().isGranted) {
      setState(() => settings.lyricsVisualizer = v);
      await settings.save();
    }
  }
}

class IconSelector extends StatelessWidget {
  final VoidCallback callback;

  const IconSelector(this.callback, {super.key});

  @override
  Widget build(BuildContext context) {
    final selected = settings.appIcon ?? 'DefaultIcon';
    return AlertDialog(
      title: Text('Select app icon'.i18n),
      contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 16),
      content: SizedBox(
        width: 360,
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
              child: Text(
                'Selecting a new icon will exit the app to apply the change!'
                    .i18n,
              ),
            ),
            for (final icon in settings.availableIcons)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: Image.asset(
                  'assets/icons/$icon.png',
                  width: 40,
                  height: 40,
                ),
                title: Text(icon),
                selected: icon == selected,
                trailing: icon == selected
                    ? Icon(Icons.check_rounded, color: context.colors.primary)
                    : null,
                onTap: () async {
                  await settings.updateAppIcon(icon);
                  callback();
                },
              ),
          ],
        ),
      ),
    );
  }
}

class FontSelector extends StatefulWidget {
  final VoidCallback callback;

  const FontSelector(this.callback, {super.key});

  @override
  _FontSelectorState createState() => _FontSelectorState();
}

class _FontSelectorState extends State<FontSelector> {
  String query = '';
  List<String> get fonts => settings.fonts
      .where((f) => f.toLowerCase().contains(query.toLowerCase()))
      .toList();

  //Font selected
  Future onTap(String font) async {
    final apply = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Warning'.i18n),
        content: Text(
          "This app isn't made for supporting many fonts, it can break layouts and overflow. Use at your own risk!"
              .i18n,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('Cancel'.i18n),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Apply'.i18n),
          ),
        ],
      ),
    );
    if (apply == null) return;
    if (apply) {
      settings.font = font;
      await settings.save();
    }
    widget.callback();
    //Global setState
    if (apply) updateTheme();
  }

  @override
  Widget build(BuildContext context) {
    final fonts = this.fonts;
    return AlertDialog(
      title: Text('Select font'.i18n),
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
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: 'Search'.i18n,
                ),
                onChanged: (q) => setState(() => query = q),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: fonts.length,
                itemBuilder: (context, i) => ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  title: Text(fonts[i]),
                  selected: fonts[i] == settings.font,
                  trailing: fonts[i] == settings.font
                      ? Icon(Icons.check_rounded, color: context.colors.primary)
                      : null,
                  onTap: () => onTap(fonts[i]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class QualitySettings extends StatelessWidget {
  const QualitySettings({super.key});

  @override
  Widget build(BuildContext context) {
    return GroupPage(
      appBar: FreezerAppBar('Quality'.i18n),
      children: [
        for (final (title, icon, field) in [
          (
            'Mobile streaming'.i18n,
            Icons.signal_cellular_alt_rounded,
            'mobile',
          ),
          ('Wifi streaming'.i18n, Icons.wifi_rounded, 'wifi'),
          ('Offline'.i18n, Icons.offline_pin_rounded, 'offline'),
          ('External downloads'.i18n, Icons.download_rounded, 'download'),
        ])
          Group(
            children: [
              ListTile(
                title: Text(title, style: context.texts.titleMedium),
                leading: LeadingIcon(icon),
              ),
              QualityPicker(field),
            ],
          ),
      ],
    );
  }
}

class QualityPicker extends StatefulWidget {
  final String field;
  const QualityPicker(this.field, {super.key});

  @override
  _QualityPickerState createState() => _QualityPickerState();
}

class _QualityPickerState extends State<QualityPicker> {
  late AudioQuality _quality;

  @override
  void initState() {
    _getQuality();
    super.initState();
  }

  //Get current quality
  void _getQuality() {
    switch (widget.field) {
      case 'mobile':
        _quality = settings.mobileQuality;
        break;
      case 'wifi':
        _quality = settings.wifiQuality;
        break;
      case 'download':
        _quality = settings.downloadQuality;
        break;
      case 'offline':
        _quality = settings.offlineQuality;
        break;
    }
  }

  //Update quality in settings
  void _updateQuality(AudioQuality q) async {
    setState(() {
      _quality = q;
    });
    switch (widget.field) {
      case 'mobile':
        settings.mobileQuality = _quality;
        settings.updateAudioServiceQuality();
        break;
      case 'wifi':
        settings.wifiQuality = _quality;
        settings.updateAudioServiceQuality();
        break;
      case 'download':
        settings.downloadQuality = _quality;
        break;
      case 'offline':
        settings.offlineQuality = _quality;
        break;
    }
    await settings.save();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 8,
          children: [
            for (final (quality, name) in [
              (AudioQuality.MP3_128, 'MP3 128'),
              (AudioQuality.MP3_320, 'MP3 320'),
              (AudioQuality.FLAC, 'FLAC'),
              if (widget.field == 'download')
                (AudioQuality.ASK, 'Ask before downloading'.i18n),
            ])
              PickChip(
                name,
                selected: _quality == quality,
                onSelected: (_) => _updateQuality(quality),
              ),
          ],
        ),
      ),
    );
  }
}

class ContentLanguage {
  String code;
  String name;
  ContentLanguage(this.code, this.name);

  static List<ContentLanguage> get all => [
    ContentLanguage('cs', 'Čeština'),
    ContentLanguage('da', 'Dansk'),
    ContentLanguage('de', 'Deutsch'),
    ContentLanguage('en', 'English'),
    ContentLanguage('us', 'English (us)'),
    ContentLanguage('es', 'Español'),
    ContentLanguage('mx', 'Español (latam)'),
    ContentLanguage('fr', 'Français'),
    ContentLanguage('hr', 'Hrvatski'),
    ContentLanguage('id', 'Indonesia'),
    ContentLanguage('it', 'Italiano'),
    ContentLanguage('hu', 'Magyar'),
    ContentLanguage('ms', 'Melayu'),
    ContentLanguage('nl', 'Nederlands'),
    ContentLanguage('no', 'Norsk'),
    ContentLanguage('pl', 'Polski'),
    ContentLanguage('br', 'Português (br)'),
    ContentLanguage('pt', 'Português (pt)'),
    ContentLanguage('ro', 'Română'),
    ContentLanguage('sk', 'Slovenčina'),
    ContentLanguage('sl', 'Slovenščina'),
    ContentLanguage('sq', 'Shqip'),
    ContentLanguage('sr', 'Srpski'),
    ContentLanguage('fi', 'Suomi'),
    ContentLanguage('sv', 'Svenska'),
    ContentLanguage('tr', 'Türkçe'),
    ContentLanguage('bg', 'Български'),
    ContentLanguage('ru', 'Pусский'),
    ContentLanguage('uk', 'Українська'),
    ContentLanguage('he', 'עִברִית'),
    ContentLanguage('ar', 'العربیة'),
    ContentLanguage('cn', '中文'),
    ContentLanguage('ja', '日本語'),
    ContentLanguage('ko', '한국어'),
    ContentLanguage('th', 'ภาษาไทย'),
  ];
}

class DeezerSettings extends StatefulWidget {
  const DeezerSettings({super.key});

  @override
  _DeezerSettingsState createState() => _DeezerSettingsState();
}

class _DeezerSettingsState extends State<DeezerSettings> {
  @override
  Widget build(BuildContext context) {
    return GroupPage(
      appBar: FreezerAppBar('Deezer'.i18n),
      children: [
        Group(
          children: [
            LinkRow(
              'Content language'.i18n,
              subtitle:
                  'Not app language, used in headers. Now'.i18n +
                  ': ${settings.deezerLanguage}',
              icon: Icons.language_rounded,
              onTap: () async {
                final language = await showChoices<String>(
                  context,
                  title: 'Select language'.i18n,
                  selected: settings.deezerLanguage,
                  choices: [
                    for (final l in ContentLanguage.all) (l.code, l.name),
                  ],
                );
                if (language == null || !mounted) return;
                setState(() => settings.deezerLanguage = language);
                await settings.save();
              },
            ),
            LinkRow(
              'Content country'.i18n,
              subtitle:
                  'Country used in headers. Now'.i18n +
                  ': ${settings.deezerCountry}',
              icon: Icons.public_rounded,
              onTap: () async {
                final country = await showCountryDialog(
                  context,
                  selected: settings.deezerCountry,
                );
                if (country == null || !mounted) return;
                setState(() => settings.deezerCountry = country);
                await settings.save();
              },
            ),
            SwitchRow(
              'Log tracks'.i18n,
              subtitle: 'Send track listen logs to Deezer, enable it for features like Flow to work properly'
                  .i18n,
              icon: Icons.history_rounded,
              value: settings.logListen,
              onChanged: (v) {
                setState(() => settings.logListen = v);
                settings.save();
              },
            ),
          ],
        ),
      ],
    );
  }
}

class FilenameTemplateDialog extends StatefulWidget {
  final String initial;
  final Function onSave;
  const FilenameTemplateDialog(this.initial, this.onSave, {super.key});

  @override
  _FilenameTemplateDialogState createState() => _FilenameTemplateDialogState();
}

class _FilenameTemplateDialogState extends State<FilenameTemplateDialog> {
  late TextEditingController _controller;
  late String _new;

  @override
  void initState() {
    _controller = TextEditingController(text: widget.initial);
    _new = _controller.value.text;
    super.initState();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    //Dialog with filename format
    return AlertDialog(
      title: Text('Downloaded tracks filename'.i18n),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(controller: _controller, onChanged: (String s) => _new = s),
          Row(
            children: [
              TextButton(
                child: Text('Reset'.i18n),
                onPressed: () {
                  _controller.value = _controller.value.copyWith(
                    text: '%artist% - %title%',
                  );
                  _new = '%artist% - %title%';
                },
              ),
              TextButton(
                child: Text('Clear'.i18n),
                onPressed: () {
                  _controller.clear();
                  _new = '';
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Valid variables are'.i18n +
                ': %artists%, %artist%, %title%, %album%, %trackNumber%, %0trackNumber%, %feats%, %playlistTrackNumber%, %0playlistTrackNumber%, %year%, %date%\n\n' +
                "If you want to use custom directory naming - use '/' as directory separator."
                    .i18n,
            style: context.texts.bodySmall!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          child: Text('Cancel'.i18n),
          onPressed: () => Navigator.of(context).pop(),
        ),
        FilledButton(
          child: Text('Save'.i18n),
          onPressed: () async {
            widget.onSave(_new);
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}

class DownloadsSettings extends StatefulWidget {
  const DownloadsSettings({super.key});

  @override
  _DownloadsSettingsState createState() => _DownloadsSettingsState();
}

class _DownloadsSettingsState extends State<DownloadsSettings> {
  double _downloadThreads = settings.downloadThreads.toDouble();
  final TextEditingController _artistSeparatorController =
      TextEditingController(text: settings.artistSeparator);

  @override
  void dispose() {
    _artistSeparatorController.dispose();
    super.dispose();
  }

  Future _selectPath() async {
    //Check permissions
    if (!await FileUtils.checkStoragePermission()) {
      Fluttertoast.showToast(
        msg: 'Storage permission denied!'.i18n,
        toastLength: Toast.LENGTH_SHORT,
        gravity: ToastGravity.BOTTOM,
      );
      return;
    }
    if (!mounted) return;
    openPage(
      context,
      DirectoryPicker(
        settings.downloadPath ?? '',
        onSelect: (String p) async {
          setState(() => settings.downloadPath = p);
          await settings.save();
        },
      ),
    );
  }

  Future _setThreads(double val) async {
    _downloadThreads = val;
    setState(() {
      settings.downloadThreads = _downloadThreads.round();
      _downloadThreads = settings.downloadThreads.toDouble();
    });
    await settings.save();

    //Prevent null
    if (val > 8 && cache.threadsWarning != true && mounted) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Warning'.i18n),
          content: Text(
            'Using too many concurrent downloads on older/weaker devices might cause crashes!'
                .i18n,
          ),
          actions: [
            TextButton(
              child: Text('Dismiss'.i18n),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      );

      cache.threadsWarning = true;
      await cache.save();
    }
  }

  void _editName(String name, void Function(String name) set) => showDialog(
    context: context,
    builder: (context) => FilenameTemplateDialog(name, (f) async {
      setState(() => set(f));
      await settings.save();
    }),
  );

  @override
  Widget build(BuildContext context) {
    return GroupPage(
      appBar: FreezerAppBar('Download Settings'.i18n),
      children: [
        Group(
          children: [
            LinkRow(
              'Download path'.i18n,
              subtitle: settings.downloadPath ?? 'Not set'.i18n,
              icon: Icons.folder_rounded,
              onTap: _selectPath,
            ),
            LinkRow(
              'Downloads naming'.i18n,
              subtitle: settings.downloadFilename,
              icon: Icons.text_format_rounded,
              onTap: () => _editName(
                settings.downloadFilename,
                (f) => settings.downloadFilename = f,
              ),
            ),
            LinkRow(
              'Singleton naming'.i18n,
              subtitle: settings.singletonFilename,
              icon: Icons.text_format_rounded,
              onTap: () => _editName(
                settings.singletonFilename,
                (f) => settings.singletonFilename = f,
              ),
            ),
            ListTile(
              title: Text('Download threads'.i18n),
              leading: const Icon(Icons.bolt_rounded),
              trailing: Text(
                '${_downloadThreads.round()}',
                style: context.texts.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Slider(
                min: 1,
                max: 16,
                divisions: 15,
                value: _downloadThreads,
                label: _downloadThreads.round().toString(),
                onChanged: (double v) => setState(() => _downloadThreads = v),
                onChangeEnd: _setThreads,
              ),
            ),
          ],
        ),
        Group(
          children: [
            SwitchRow(
              'Create folders for artist'.i18n,
              icon: Icons.person_rounded,
              value: settings.artistFolder,
              onChanged: (v) {
                setState(() => settings.artistFolder = v);
                settings.save();
              },
            ),
            SwitchRow(
              'Create folders for albums'.i18n,
              icon: Icons.album_rounded,
              value: settings.albumFolder,
              onChanged: (v) {
                setState(() => settings.albumFolder = v);
                settings.save();
              },
            ),
            SwitchRow(
              'Create folder for playlist'.i18n,
              icon: Icons.queue_music_rounded,
              value: settings.playlistFolder,
              onChanged: (v) {
                setState(() => settings.playlistFolder = v);
                settings.save();
              },
            ),
            SwitchRow(
              'Separate albums by discs'.i18n,
              icon: Icons.folder_copy_rounded,
              value: settings.albumDiscFolder,
              onChanged: (v) {
                setState(() => settings.albumDiscFolder = v);
                settings.save();
              },
            ),
          ],
        ),
        Group(
          children: [
            LinkRow(
              'Tags'.i18n,
              icon: Icons.label_rounded,
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => openPage(context, const TagSelectionScreen()),
            ),
            ListTile(
              title: Text('Artist separator'.i18n),
              leading: const Icon(Icons.sell_rounded),
              trailing: SizedBox(
                width: 84,
                child: TextField(
                  controller: _artistSeparatorController,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                  ),
                  onChanged: (s) async {
                    settings.artistSeparator = s;
                    await settings.save();
                  },
                ),
              ),
            ),
            SwitchRow(
              'Download .LRC lyrics'.i18n,
              icon: Icons.lyrics_rounded,
              value: settings.downloadLyrics,
              onChanged: (v) {
                setState(() => settings.downloadLyrics = v);
                settings.save();
              },
            ),
            SwitchRow(
              'Overwrite already downloaded files'.i18n,
              icon: Icons.file_copy_rounded,
              value: settings.overwriteDownload,
              onChanged: (v) {
                setState(() => settings.overwriteDownload = v);
                settings.save();
              },
            ),
          ],
        ),
        Group(
          children: [
            SwitchRow(
              'Save cover file for every track'.i18n,
              icon: Icons.image_rounded,
              value: settings.trackCover,
              onChanged: (v) {
                setState(() => settings.trackCover = v);
                settings.save();
              },
            ),
            SwitchRow(
              'Save album cover'.i18n,
              icon: Icons.photo_album_rounded,
              value: settings.albumCover,
              onChanged: (v) {
                setState(() => settings.albumCover = v);
                settings.save();
              },
            ),
            ListTile(
              title: Text('Album cover resolution'.i18n),
              subtitle: Text(
                "WARNING: Resolutions above 1200 aren't officially supported"
                    .i18n,
              ),
              leading: const Icon(Icons.photo_size_select_large_rounded),
              trailing: Text(
                '${settings.albumArtResolution}',
                style: context.texts.titleMedium,
              ),
              onTap: () async {
                final size = await showChoices<int>(
                  context,
                  title: 'Album cover resolution'.i18n,
                  selected: settings.albumArtResolution,
                  choices: [
                    for (final i in [400, 800, 1000, 1200, 1400, 1600, 1800])
                      (i, '$i'),
                  ],
                );
                if (size == null || !mounted) return;
                setState(() => settings.albumArtResolution = size);
                await settings.save();
              },
            ),
            SwitchRow(
              'Create .nomedia files'.i18n,
              subtitle: 'To prevent gallery being filled with album art'.i18n,
              icon: Icons.hide_image_rounded,
              value: settings.nomediaFiles,
              onChanged: (v) {
                setState(() => settings.nomediaFiles = v);
                settings.save();
              },
            ),
          ],
        ),
        Group(
          children: [
            LinkRow(
              'Download Log'.i18n,
              icon: Icons.article_rounded,
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => openPage(context, const DownloadLogViewer()),
            ),
          ],
        ),
      ],
    );
  }
}

class TagOption {
  String title;
  String value;
  TagOption(this.title, this.value);
}

class TagSelectionScreen extends StatefulWidget {
  const TagSelectionScreen({super.key});

  @override
  _TagSelectionScreenState createState() => _TagSelectionScreenState();
}

class _TagSelectionScreenState extends State<TagSelectionScreen> {
  List<TagOption> tags = [
    TagOption('Title'.i18n, 'title'),
    TagOption('Album'.i18n, 'album'),
    TagOption('Artist'.i18n, 'artist'),
    TagOption('Track number'.i18n, 'track'),
    TagOption('Disc number'.i18n, 'disc'),
    TagOption('Album artist'.i18n, 'albumArtist'),
    TagOption('Date/Year'.i18n, 'date'),
    TagOption('Label'.i18n, 'label'),
    TagOption('ISRC'.i18n, 'isrc'),
    TagOption('UPC'.i18n, 'upc'),
    TagOption('Track total'.i18n, 'trackTotal'),
    TagOption('BPM'.i18n, 'bpm'),
    TagOption('Unsynchronized lyrics'.i18n, 'lyrics'),
    TagOption('Genre'.i18n, 'genre'),
    TagOption('Contributors'.i18n, 'contributors'),
    TagOption('Album art'.i18n, 'art'),
  ];

  @override
  Widget build(BuildContext context) {
    return GroupPage(
      appBar: FreezerAppBar('Tags'.i18n),
      children: [
        Group(
          children: [
            for (final tag in tags)
              SwitchListTile(
                title: Text(tag.title),
                value: settings.tags.contains(tag.value),
                onChanged: (v) async {
                  //Update
                  if (v) {
                    settings.tags.add(tag.value);
                  } else {
                    settings.tags.remove(tag.value);
                  }
                  setState(() {});
                  await settings.save();
                },
              ),
          ],
        ),
      ],
    );
  }
}

class GeneralSettings extends StatefulWidget {
  const GeneralSettings({super.key});

  @override
  _GeneralSettingsState createState() => _GeneralSettingsState();
}

class _GeneralSettingsState extends State<GeneralSettings> {
  void _setOffline(bool v) {
    if (v) {
      setState(() => settings.offlineMode = true);
      return;
    }
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text('Logging in...'.i18n),
        content: const Loading(compact: true),
      ),
    );
    final navigator = Navigator.of(context, rootNavigator: true);
    deezerAPI
        .authorize()
        .then((v) async {
          if (v) {
            if (mounted) setState(() => settings.offlineMode = false);
          } else {
            Fluttertoast.showToast(
              msg: 'Error logging in, check your internet connections.'.i18n,
              gravity: ToastGravity.BOTTOM,
              toastLength: Toast.LENGTH_SHORT,
            );
          }
        })
        .whenComplete(navigator.pop);
  }

  Future _lastFM() async {
    if (settings.lastFMUsername == null) {
      await showDialog(
        context: context,
        builder: (context) => const LastFMLogin(),
      );
      if (mounted) setState(() {});
      return;
    }
    //Log out
    settings.lastFMUsername = null;
    settings.lastFMPassword = null;
    await settings.save();
    await GetIt.I<AudioPlayerHandler>().disableLastFM();
    if (mounted) setState(() {});
    Fluttertoast.showToast(msg: 'Logged out!'.i18n);
  }

  Future _logOut() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Log out'.i18n),
        content: Text('Are you sure you want to log out?'.i18n),
        actions: <Widget>[
          TextButton(
            child: Text('Cancel'.i18n),
            onPressed: () => Navigator.of(context).pop(),
          ),
          FilledButton(
            child: Text('Continue'.i18n),
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (yes ?? false) await logOut();
  }

  @override
  Widget build(BuildContext context) {
    final error = context.colors.error;
    return GroupPage(
      appBar: FreezerAppBar('General'.i18n),
      children: [
        Group(
          children: [
            SwitchRow(
              'Offline mode'.i18n,
              subtitle: 'Will be overwritten on start.'.i18n,
              icon: Icons.cloud_off_rounded,
              value: settings.offlineMode,
              onChanged: _setOffline,
            ),
            SwitchRow(
              'Ignore interruptions'.i18n,
              subtitle: 'Requires app restart to apply!'.i18n,
              icon: Icons.notifications_off_rounded,
              value: settings.ignoreInterruptions,
              onChanged: (v) async {
                setState(() => settings.ignoreInterruptions = v);
                await settings.save();
              },
            ),
            SwitchRow(
              'Enable equalizer'.i18n,
              subtitle: 'Might enable some equalizer apps to work. Requires restart of ReFreezer'
                  .i18n,
              icon: Icons.equalizer_rounded,
              value: settings.enableEqualizer,
              onChanged: (v) {
                setState(() => settings.enableEqualizer = v);
                settings.save();
              },
            ),
          ],
        ),
        Group(
          children: [
            LinkRow(
              'LastFM'.i18n,
              subtitle: (settings.lastFMUsername != null)
                  ? 'Log out'.i18n
                  : 'Login to enable scrobbling.'.i18n,
              icon: Icons.graphic_eq_rounded,
              onTap: _lastFM,
            ),
            LinkRow(
              'Copy ARL'.i18n,
              subtitle: 'Copy userToken/ARL Cookie for use in other apps.'.i18n,
              icon: Icons.key_rounded,
              onTap: () async {
                await Clipboard.setData(
                  ClipboardData(text: settings.arl ?? ''),
                );
                await Fluttertoast.showToast(msg: 'Copied'.i18n);
              },
            ),
            LinkRow(
              'Application Log'.i18n,
              icon: Icons.article_rounded,
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => openPage(context, const ApplicationLogViewer()),
            ),
          ],
        ),
        Group(
          children: [
            ListTile(
              title: Text('Log out'.i18n),
              leading: const Icon(Icons.logout_rounded),
              textColor: error,
              iconColor: error,
              onTap: _logOut,
            ),
          ],
        ),
      ],
    );
  }
}

class LastFMLogin extends StatefulWidget {
  const LastFMLogin({super.key});

  @override
  _LastFMLoginState createState() => _LastFMLoginState();
}

class _LastFMLoginState extends State<LastFMLogin> {
  String _username = '';
  String _password = '';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Login to LastFM'.i18n),
      scrollable: true,
      content: AutofillGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            TextField(
              decoration: InputDecoration(hintText: 'Username'.i18n),
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              onChanged: (v) => _username = v,
            ),
            TextField(
              obscureText: true,
              decoration: InputDecoration(hintText: 'Password'.i18n),
              autofillHints: const [AutofillHints.password],
              onChanged: (v) => _password = v,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          child: Text('Cancel'.i18n),
          onPressed: () => Navigator.of(context).pop(),
        ),
        FilledButton(
          child: Text('Login'.i18n),
          onPressed: () async {
            LastFM last;
            try {
              last = await LastFM.authenticate(
                apiKey: Env.lastFmApiKey,
                apiSecret: Env.lastFmApiSecret,
                username: _username,
                passwordHash: LastFM.hashPassword(_password),
              );
            } catch (e) {
              Logger.root.severe('Error authorizing LastFM: $e');
              Fluttertoast.showToast(msg: 'Authorization error!'.i18n);
              return;
            }
            //Save
            settings.lastFMUsername = last.username;
            settings.lastFMPassword = last.passwordHash;
            await settings.save();
            await GetIt.I<AudioPlayerHandler>().authorizeLastFM();
            if (context.mounted) Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}

class StorageInfo {
  final String rootDir;
  final String appFilesDir;
  final int availableBytes;

  StorageInfo({
    required this.rootDir,
    required this.appFilesDir,
    required this.availableBytes,
  });
}

Future<List<StorageInfo>> getStorageInfo() async {
  final externalDirectories = await Native.storageDirectories;

  List<StorageInfo> storageInfoList = [];

  if (externalDirectories.isNotEmpty) {
    for (var dir in externalDirectories) {
      storageInfoList.add(
        StorageInfo(
          rootDir: dir,
          appFilesDir: dir,
          availableBytes: await Native.freeSpace(dir),
        ),
      );
    }
  }

  return storageInfoList;
}

class DirectoryPicker extends StatefulWidget {
  final String initialPath;
  final Function onSelect;
  const DirectoryPicker(this.initialPath, {required this.onSelect, super.key});

  @override
  _DirectoryPickerState createState() => _DirectoryPickerState();
}

class _DirectoryPickerState extends State<DirectoryPicker> {
  late String _path;
  String? _previous;
  String? _root;

  @override
  void initState() {
    _path = widget.initialPath;
    super.initState();
  }

  Future _resetPath() async {
    final appFilesDir = await getApplicationDocumentsDirectory();
    setState(() => _path = appFilesDir.path);
  }

  Future _selectStorage() async {
    final picked = await showDialog<(int, StorageInfo)>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Select storage'.i18n),
        contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 16),
        content: FutureBuilder(
          future: getStorageInfo(),
          builder: (context, snapshot) {
            if (snapshot.hasError) return const ErrorScreen();
            if (!snapshot.hasData) return const Loading(compact: true);
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, info) in snapshot.data!.indexed)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      title: Text(info.rootDir),
                      subtitle: Text(filesize(info.availableBytes)),
                      leading: const Icon(Icons.sd_card_rounded),
                      onTap: () => Navigator.of(context).pop((i, info)),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final (i, info) = picked;
    setState(() {
      _path = info.appFilesDir;
      _root = i == 0 ? info.rootDir : info.appFilesDir;
    });
  }

  void _goUp() {
    if (_root == _path) {
      Fluttertoast.showToast(
        msg: 'Permission denied'.i18n,
        gravity: ToastGravity.BOTTOM,
      );
      return;
    }
    setState(() {
      _previous = _path;
      _path = Directory(_path).parent.path;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: FreezerAppBar(
        'Pick-a-Path'.i18n,
        actions: <Widget>[
          IconButton(
            icon: Icon(
              Icons.sd_card_rounded,
              semanticLabel: 'Select storage'.i18n,
            ),
            onPressed: _selectStorage,
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        child: FloatingActionButton(
          child: Icon(Icons.check_rounded, semanticLabel: 'Save'.i18n),
          onPressed: () {
            //When folder confirmed
            widget.onSelect(_path);
            Navigator.of(context).pop();
          },
        ),
      ),
      body: SideSafe(
        child: FutureBuilder(
          future: Directory(_path).list().toList(),
          builder:
              (
                BuildContext context,
                AsyncSnapshot<List<FileSystemEntity>> snapshot,
              ) {
                //On error go to last good path
                if (snapshot.hasError) {
                  Future.delayed(const Duration(milliseconds: 50), () {
                    if (!mounted) return;
                    if (_previous == null) {
                      _resetPath();
                      return;
                    }
                    setState(() => _path = _previous!);
                  });
                }
                if (!snapshot.hasData) return const Loading();

                final folders = snapshot.data!.whereType<Directory>().toList()
                  ..sort(
                    (a, b) =>
                        a.path.toLowerCase().compareTo(b.path.toLowerCase()),
                  );
                return ListView(
                  padding: EdgeInsets.only(bottom: BottomGap.of(context) + 72),
                  children: <Widget>[
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        context.look.margin,
                        4,
                        context.look.margin,
                        10,
                      ),
                      child: Text(
                        _path,
                        style: context.texts.bodyMedium!.copyWith(
                          color: context.colors.primary,
                        ),
                      ),
                    ),
                    ListTile(
                      title: Text('Go up'.i18n),
                      leading: const LeadingIcon(Icons.arrow_upward_rounded),
                      onTap: _goUp,
                    ),
                    for (final folder in folders)
                      ListTile(
                        title: Text(folder.path.split('/').last),
                        leading: const LeadingIcon(Icons.folder_rounded),
                        onTap: () => setState(() {
                          _previous = _path;
                          _path = folder.path;
                        }),
                      ),
                  ],
                );
              },
        ),
      ),
    );
  }
}

class CreditsScreen extends StatefulWidget {
  const CreditsScreen({super.key});

  @override
  _CreditsScreenState createState() => _CreditsScreenState();
}

class _CreditsScreenState extends State<CreditsScreen> {
  String _version = '';

  static final List<List<String>> translators = [
    ['Andrea', 'Resident Polyglot, Italian and just about everything else <3'],
    ['ovosimpatico', 'Portuguese & Spanish'],
    ['PanChi', 'German'],
  ];

  static final List<List<String>> freezerTranslators = [
    ['Xandar Null', 'Arabic'],
    ['Markus', 'German'],
    ['Andrea', 'Italian'],
    ['Diego Hiro', 'Portuguese'],
    ['Orfej', 'Russian'],
    ['Chino Pacia', 'Filipino'],
    ['ArcherDelta & PetFix', 'Spanish'],
    ['Shazzaam', 'Croatian'],
    ['VIRGIN_KLM', 'Greek'],
    ['koreezzz', 'Korean'],
    ['Fwwwwwwwwwweze', 'French'],
    ['kobyrevah', 'Hebrew'],
    ['HoScHaKaL', 'Turkish'],
    ['MicroMihai', 'Romanian'],
    ['LenteraMalam', 'Indonesian'],
    ['RTWO2', 'Persian'],
  ];

  @override
  void initState() {
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = 'v${info.version}');
    });
    super.initState();
  }

  Widget _person(String name, String what, {VoidCallback? onTap}) => ListTile(
    minTileHeight: 58,
    title: Text(name),
    subtitle: Text(what),
    onTap: onTap,
  );

  @override
  Widget build(BuildContext context) {
    return GroupPage(
      appBar: FreezerAppBar('About'.i18n),
      children: [
        const FreezerTitle(),
        Text(
          _version,
          textAlign: TextAlign.center,
          style: context.texts.bodyMedium!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        Group(
          children: [
            _person(
              'DJDoubleD',
              'Developer, tester, new icon & logo, some translations, ...',
            ),
            for (final t in translators) _person(t[0], t[1]),
          ],
        ),
        Group(
          children: [
            LinkRow(
              'Repository'.i18n,
              subtitle: 'Source code, report issues there.'.i18n,
              icon: Icons.code_rounded,
              onTap: () =>
                  launchUrlString('https://github.com/DJDoubleD/ReFreezer'),
            ),
            LinkRow(
              'Crowdin'.i18n,
              subtitle: 'Help translating this app on Crowdin!'.i18n,
              icon: ReFreezerIcons.crowdin,
              onTap: () =>
                  launchUrlString('https://crowdin.com/project/refreezer'),
            ),
            LinkRow(
              'Donate'.i18n,
              subtitle: 'You should rather support your favorite artists, instead of this app!'
                  .i18n,
              icon: Icons.volunteer_activism_rounded,
              onTap: () {
                showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text('Donate'.i18n),
                    content: Text(
                      'No really, go support your favorite artists instead ;)'
                          .i18n,
                    ),
                    actions: [
                      TextButton(
                        child: const Text('OK'),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
        Group(
          children: [
            ExpansionTile(
              leading: Image.asset(
                'assets/icon_legacy.png',
                width: 28,
                height: 28,
              ),
              title: Text('The original freezer development team'.i18n),
              children: [
                _person('exttex', 'Developer'),
                _person(
                  'Bas Curtiz',
                  'Icon, logo, banner, design suggestions, tester',
                ),
                _person('Tobs', 'Alpha testers'),
                _person('Deemix', 'Better app <3'),
                _person('Xandar Null', 'Tester, translations help'),
                _person(
                  'Francesco',
                  'Tester',
                  onTap: () {
                    setState(
                      () => settings.primaryColor = const Color(0xff333333),
                    );
                    updateTheme();
                    settings.save();
                  },
                ),
                _person('Annexhack', 'Android Auto help'),
                for (final t in freezerTranslators) _person(t[0], t[1]),
              ],
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.look.margin),
          child: Text(
            'Huge thanks to all the contributors! <3'.i18n,
            textAlign: TextAlign.center,
            style: context.texts.bodyMedium,
          ),
        ),
      ],
    );
  }
}
