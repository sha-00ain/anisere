import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/live_tv/data/live_tv_controller.dart';
import 'package:anisere/features/live_tv/domain/live_channel.dart';
import 'package:anisere/features/media/presentation/widgets/network_poster.dart';
import 'package:anisere/features/player/domain/playback_source.dart';
import 'package:anisere/features/player/presentation/player_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Live TV: channels whose stream answered the last check, in a grid with category chips.
/// The lists are downloaded again in the background (see [LiveTvController]).
class LiveTvScreen extends ConsumerStatefulWidget {
  const LiveTvScreen({super.key});

  @override
  ConsumerState<LiveTvScreen> createState() => _LiveTvScreenState();
}

class _LiveTvScreenState extends ConsumerState<LiveTvScreen> {
  String _category = 'All';
  String _query = '';
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _play(LiveChannel channel) {
    ref.read(liveTvControllerProvider.notifier).addRecent(channel.id);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext routeContext) => PlayerScreen(
          source: PlaybackSource(
            url: channel.url,
            title: channel.name,
            headers: channel.headers,
            isLive: true,
          ),
        ),
      ),
    );
  }

  List<String> _categories(List<LiveChannel> channels, LiveTvState state) {
    final Map<String, int> counts = <String, int>{};
    for (final LiveChannel channel in channels) {
      counts.update(liveCategoryFor(state.selectedDef, channel), (int n) => n + 1, ifAbsent: () => 1);
    }
    final List<String> names = counts.keys.where((String c) => c != 'Other').toList()
      ..sort((String a, String b) => counts[b]!.compareTo(counts[a]!));
    return <String>[
      'All',
      if (state.favorites.isNotEmpty) 'Favorites',
      if (state.recents.isNotEmpty) 'Recent',
      ...names,
      if (counts.containsKey('Other')) 'Other',
    ];
  }

  bool _matches(LiveChannel channel, LiveTvState state) {
    switch (_category) {
      case 'All':
        break;
      case 'Favorites':
        if (!state.favorites.contains(channel.id)) {
          return false;
        }
      case 'Recent':
        if (!state.recents.contains(channel.id)) {
          return false;
        }
      default:
        if (liveCategoryFor(state.selectedDef, channel) != _category) {
          return false;
        }
    }
    if (_query.isEmpty) {
      return true;
    }
    return channel.name.toLowerCase().contains(_query) ||
        (channel.group ?? '').toLowerCase().contains(_query);
  }

  @override
  Widget build(BuildContext context) {
    final LiveTvState state = ref.watch(liveTvControllerProvider);
    final LiveSourceState current = state.current;
    final List<String> categories = _categories(current.channels, state);
    final String category = categories.contains(_category) ? _category : 'All';
    if (category != _category) {
      _category = category;
    }
    final List<LiveChannel> shown =
        current.channels.where((LiveChannel c) => _matches(c, state)).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Live TV', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: <Widget>[
          IconButton(
            tooltip: 'Check channels again',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: current.syncing
                ? null
                : () => ref.read(liveTvControllerProvider.notifier).refresh(state.selected),
          ),
        ],
        bottom: current.syncing
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(
                  minHeight: 3,
                  value: current.total == 0 ? null : current.checked / current.total,
                ),
              )
            : null,
      ),
      body: Column(
        children: <Widget>[
          // Sources: every source has the same channels from another place, so when one does
          // not work the user picks another. The categories below belong to the chosen source.
          SizedBox(
            height: 52,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              scrollDirection: Axis.horizontal,
              itemCount: liveSources.length,
              separatorBuilder: (BuildContext context, int index) => const SizedBox(width: 8),
              itemBuilder: (BuildContext context, int index) {
                final LiveSourceDef source = liveSources[index];
                final int count = state.stateOf(source.id).channels.length;
                return ChoiceChip(
                  avatar: const Icon(Icons.tv_rounded, size: 16),
                  label: Text(count > 0 ? '${source.name} · $count' : source.name),
                  selected: source.id == state.selected,
                  onSelected: (_) {
                    setState(() => _category = 'All');
                    ref.read(liveTvControllerProvider.notifier).select(source.id);
                  },
                );
              },
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (BuildContext context, int index) => const SizedBox(width: 8),
              itemBuilder: (BuildContext context, int index) => ChoiceChip(
                label: Text(categories[index]),
                selected: category == categories[index],
                onSelected: (_) => setState(() => _category = categories[index]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _search,
              onChanged: (String value) => setState(() => _query = value.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Search channels...',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                      ),
                filled: true,
                fillColor: AppColors.surface,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          if (current.syncing || current.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  current.error != null
                      ? '${current.error} Try another source.'
                      : 'Checking channels ${current.checked}/${current.total}. Only working channels are shown.',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: shown.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        current.syncing
                            ? 'Looking for working channels...'
                            : 'No working channels here right now. Try another source.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 190,
                      mainAxisExtent: 128,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: shown.length,
                    itemBuilder: (BuildContext context, int index) {
                      final LiveChannel channel = shown[index];
                      return _ChannelTile(
                        channel: channel,
                        favorite: state.favorites.contains(channel.id),
                        onTap: () => _play(channel),
                        onFavorite: () => ref
                            .read(liveTvControllerProvider.notifier)
                            .toggleFavorite(channel.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({
    required this.channel,
    required this.favorite,
    required this.onTap,
    required this.onFavorite,
  });

  final LiveChannel channel;
  final bool favorite;
  final VoidCallback onTap;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(Icons.circle, size: 8, color: Colors.greenAccent),
                  const SizedBox(width: 5),
                  const Text('LIVE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  InkWell(
                    onTap: onFavorite,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        favorite ? Icons.favorite : Icons.favorite_border,
                        size: 18,
                        color: favorite ? Colors.redAccent : Colors.white38,
                      ),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                  child: NetworkPoster(url: channel.logo, fit: BoxFit.contain),
                ),
              ),
              Text(
                channel.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
