import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';

import '../api/deezer.dart';
import '../api/definitions.dart';
import '../service/audio_service.dart';
import '../settings.dart';
import '../translations.i18n.dart';
import '../ui/elements.dart';
import '../ui/error.dart';
import '../ui/menu.dart';
import 'cached_image.dart';
import 'details_screens.dart';
import 'theme/look.dart';
import 'tiles.dart';
import 'widgets/page.dart';
import 'widgets/states.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => RootPage(
    title: 'Home'.i18n,
    slivers: const [SliverToBoxAdapter(child: HomePageScreen())],
  );
}

/// Name and logo, on the login and about screens
class FreezerTitle extends StatelessWidget {
  const FreezerTitle({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/icon.png', width: 96, height: 96),
        const SizedBox(height: 12),
        Text('ReFreezer', style: context.texts.displaySmall),
      ],
    ),
  );
}

/// Page of a Deezer channel (charts, genres, moods...)
class ChannelScreen extends StatelessWidget {
  final String title;
  final DeezerChannel channel;
  const ChannelScreen({super.key, required this.title, required this.channel});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: FreezerAppBar(title),
    body: SideSafe(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: BottomGap.of(context)),
        child: HomePageScreen(channel: channel),
      ),
    ),
  );
}

class HomePageScreen extends StatefulWidget {
  final HomePage? homePage;
  final DeezerChannel? channel;
  const HomePageScreen({this.homePage, this.channel, super.key});

  /// After logging out, the next account has another page
  static void forget() => _HomePageScreenState._last = null;

  @override
  _HomePageScreenState createState() => _HomePageScreenState();
}

class _HomePageScreenState extends State<HomePageScreen> {
  //Coming back to the tab shows the last page right away
  static HomePage? _last;

  HomePage? _homePage;
  bool _cancel = false;
  bool _error = false;

  void _loadChannel() async {
    HomePage? hp;
    //Fetch channel from api
    try {
      hp = await deezerAPI.getChannel(widget.channel?.target ?? '');
    } catch (e) {
      if (kDebugMode) {
        print(e);
      }
    }
    if (_cancel) return;
    if (hp == null) {
      //On error
      setState(() => _error = true);
      return;
    }
    setState(() => _homePage = hp);
  }

  void _loadHomePage() async {
    //Load local
    _homePage = _last;
    try {
      if (_last == null) {
        HomePage hp = await HomePage().load();
        if (_cancel) return;
        setState(() => _homePage = hp);
      }
    } catch (e) {
      if (kDebugMode) {
        print(e);
      }
    }
    //On background load from API
    try {
      if (settings.offlineMode) await deezerAPI.authorize();
      HomePage hp = await deezerAPI.homePage();
      if (_cancel) return;
      if (hp.sections.isEmpty) return;
      setState(() => _homePage = _last = hp);
      //Save to cache
      await _homePage?.save();
    } catch (e) {
      if (kDebugMode) {
        print(e);
      }
    }
  }

  void _load() {
    if (widget.channel != null) {
      _loadChannel();
      return;
    }
    if (widget.channel == null && widget.homePage == null) {
      _loadHomePage();
      return;
    }
    if (widget.homePage?.sections == null ||
        widget.homePage!.sections.isEmpty) {
      _loadHomePage();
      return;
    }
    //Already have data
    setState(() => _homePage = widget.homePage);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cancel = true;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error) return const ErrorScreen();
    if (_homePage == null) return const _HomeBones();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, section) in _homePage!.sections.indexed)
          HomePageSectionWidget(section, first: i == 0),
      ],
    );
  }
}

class _HomeBones extends StatelessWidget {
  const _HomeBones();

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    return Bones(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: look.margin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Bone(height: 132, radius: look.groupRadius),
            for (int i = 0; i < 2; i++) ...[
              const SizedBox(height: 34),
              const Bone(width: 180, height: 20),
              const SizedBox(height: 16),
              SizedBox(
                height: look.cardWidth,
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  maxWidth: double.infinity,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (int j = 0; j < 4; j++) ...[
                        Bone(
                          width: look.cardWidth,
                          height: look.cardWidth,
                          radius: look.cardRadius,
                        ),
                        const SizedBox(width: 14),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class HomePageSectionWidget extends StatelessWidget {
  final HomePageSection section;
  final bool first;
  const HomePageSectionWidget(this.section, {super.key, this.first = false});

  @override
  Widget build(BuildContext context) {
    final items = (section.items ?? []).whereType<HomePageItem>().toList();
    final title = section.title ?? '';
    final flows =
        items.isNotEmpty && items.every((i) => i.type == HomePageItemType.FLOW);
    if (flows) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          //On top of the page Flow speaks for itself
          if (first)
            const SizedBox(height: 6)
          else if (title.isNotEmpty)
            SectionTitle(title),
          FlowSection([for (final i in items) i.value as DeezerFlow]),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title.isNotEmpty)
          SectionTitle(
            title,
            top: first ? 4 : 20,
            onMore: section.hasMore ?? false
                ? () => openPage(
                    context,
                    ChannelScreen(
                      title: title,
                      channel: DeezerChannel(target: section.pagePath),
                    ),
                  )
                : null,
          ),
        if (section.layout == HomePageSectionLayout.GRID)
          _Grid(items)
        else
          CardRow(children: [for (final i in items) HomePageItemWidget(i)]),
      ],
    );
  }
}

class _Grid extends StatelessWidget {
  final List<HomePageItem> items;
  const _Grid(this.items);

  @override
  Widget build(BuildContext context) {
    const gap = 14.0;
    final margin = context.look.margin;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: margin),
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = items.any((i) => i.type == HomePageItemType.CHANNEL);
          final columns = (box.maxWidth / (wide ? 190 : 150)).round().clamp(
            2,
            8,
          );
          final width = ((box.maxWidth - gap * (columns - 1)) / columns)
              .floorToDouble();
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final i in items) HomePageItemWidget(i, width: width),
            ],
          );
        },
      ),
    );
  }
}

/// Flow: the first one big, the moods next to and below it
class FlowSection extends StatelessWidget {
  final List<DeezerFlow> flows;
  const FlowSection(this.flows, {super.key});

  @override
  Widget build(BuildContext context) {
    if (flows.isEmpty) return const SizedBox.shrink();
    final look = context.look;
    final main = flows.first;
    final beside = flows.skip(1).take(2).toList();
    final below = flows.skip(3).toList();
    final height = MediaQuery.textScalerOf(context).scale(132).clamp(132, 190);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: look.margin),
          child: SizedBox(
            height: height.toDouble(),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 3,
                  child: BlurredTile(
                    image: main.cover?.card,
                    radius: look.groupRadius,
                    dim: .12,
                    onTap: () => playFlow(main),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            main.title ?? 'Flow'.i18n,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.headlineMedium!.copyWith(
                              color: Colors.white,
                            ),
                          ),
                          const ExcludeSemantics(child: _WhitePlay()),
                        ],
                      ),
                    ),
                  ),
                ),
                if (beside.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: Column(
                      children: [
                        for (final (i, flow) in beside.indexed) ...[
                          if (i > 0) const SizedBox(height: 12),
                          Expanded(child: FlowTile(flow)),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (below.isNotEmpty) ...[
          const SizedBox(height: 12),
          CardRow(
            children: [
              for (final flow in below)
                SizedBox(width: 128, height: 60, child: FlowTile(flow)),
            ],
          ),
        ],
      ],
    );
  }
}

void playFlow(DeezerFlow flow) =>
    GetIt.I<AudioPlayerHandler>().playFromSmartTrackList(
      SmartTrackList(id: 'flow', title: flow.title, flowType: flow.id),
    );

/// A mood of Flow
class FlowTile extends StatelessWidget {
  final DeezerFlow flow;
  const FlowTile(this.flow, {super.key});

  @override
  Widget build(BuildContext context) => BlurredTile(
    image: flow.cover?.thumb,
    radius: 16,
    onTap: () => playFlow(flow),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          flow.title ?? '',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.texts.titleMedium!.copyWith(color: Colors.white),
        ),
      ),
    ),
  );
}

class _WhitePlay extends StatelessWidget {
  const _WhitePlay();

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: const BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
    ),
    child: const Icon(
      Icons.play_arrow_rounded,
      color: Color(0xff17181a),
      size: 30,
    ),
  );
}

class HomePageItemWidget extends StatelessWidget {
  final HomePageItem item;
  final double? width;
  const HomePageItemWidget(this.item, {super.key, this.width});

  @override
  Widget build(BuildContext context) {
    switch (item.type) {
      case HomePageItemType.FLOW:
        return SizedBox(
          width: width ?? 128,
          height: 60,
          child: FlowTile(item.value),
        );
      case HomePageItemType.SMARTTRACKLIST:
        return SmartTrackListTile(
          item.value,
          width: width,
          onTap: () =>
              GetIt.I<AudioPlayerHandler>().playFromSmartTrackList(item.value),
        );
      case HomePageItemType.ALBUM:
        return AlbumCard(
          item.value,
          width: width,
          onTap: () => openPage(context, AlbumDetails(item.value)),
          onHold: () =>
              MenuSheet().defaultAlbumMenu(item.value, context: context),
        );
      case HomePageItemType.ARTIST:
        return ArtistTile(
          item.value,
          width: width,
          onTap: () => openPage(context, ArtistDetails(item.value)),
          onHold: () =>
              MenuSheet().defaultArtistMenu(item.value, context: context),
        );
      case HomePageItemType.PLAYLIST:
        return PlaylistCardTile(
          item.value,
          width: width,
          onTap: () => openPage(context, PlaylistDetails(item.value)),
          onHold: () =>
              MenuSheet().defaultPlaylistMenu(item.value, context: context),
        );
      case HomePageItemType.CHANNEL:
        return ChannelTile(
          item.value,
          width: width,
          onTap: () => openPage(
            context,
            ChannelScreen(
              title: item.value.title.toString(),
              channel: item.value,
            ),
          ),
        );
      case HomePageItemType.SHOW:
        return ShowCard(
          item.value,
          width: width,
          onTap: () => openPage(context, ShowScreen(item.value)),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}
