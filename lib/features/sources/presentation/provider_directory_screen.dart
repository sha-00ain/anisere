import 'dart:convert';

import 'package:anisere/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ProviderDirectoryScreen extends StatefulWidget {
  const ProviderDirectoryScreen({super.key});

  @override
  State<ProviderDirectoryScreen> createState() => _ProviderDirectoryScreenState();
}

class _ProviderDirectoryScreenState extends State<ProviderDirectoryScreen> {
  late final Future<List<Map<String, dynamic>>> _providers = _load();
  final TextEditingController _searchController = TextEditingController();
  String _filter = 'all';
  String _query = '';

  Future<List<Map<String, dynamic>>> _load() async {
    final String raw = await rootBundle.loadString('assets/provider_catalog.json');
    final Map<String, dynamic> json = jsonDecode(raw) as Map<String, dynamic>;
    return (json['providers'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .toList(growable: false);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _category(String kind) {
    if (kind == 'metadata-api') return 'METADATA';
    if (kind == 'm3u') return 'LIVE TV';
    final List<String> parts = <String>[
      if (kind.contains('api')) 'API',
      if (kind.contains('embed')) 'EMBED',
      if (kind.contains('scrap')) 'PAGE',
      if (kind.contains('m3u')) 'PLAYLIST',
    ];
    return parts.isEmpty ? kind.toUpperCase() : parts.join(' • ');
  }

  bool _matches(Map<String, dynamic> item) {
    final String kind = '${item['kind']}';
    if (_filter == 'Metadata' && kind != 'metadata-api') return false;
    if (_filter == 'Live TV' && kind != 'm3u') return false;
    if (_filter != 'all' && _filter != 'Metadata' && _filter != 'Live TV' &&
        !kind.split('-').contains(_filter.toLowerCase())) return false;
    if (_query.isEmpty) return true;
    final String haystack = <Object?>[
      item['name'], item['id'], item['base'], item['state'],
      ...(item['related'] as List<dynamic>? ?? const <dynamic>[]),
    ].join(' ').toLowerCase();
    return haystack.contains(_query.toLowerCase());
  }

  IconData _iconFor(String kind) {
    if (kind == 'metadata-api') return Icons.movie_filter_outlined;
    if (kind == 'm3u') return Icons.live_tv_rounded;
    if (kind.contains('embed')) return Icons.ondemand_video_rounded;
    if (kind.contains('api')) return Icons.hub_outlined;
    return Icons.language_rounded;
  }

  Color _statusColor(String state) {
    if (state == 'integrated-existing' || state == 'integrated-live-tv' ||
        state == 'existing-bdix-reference-preserved') return AppColors.accentWarm;
    return AppColors.textSecondary;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Source library'),
      actions: <Widget>[
        IconButton(
          tooltip: 'Clear search',
          onPressed: () {
            _searchController.clear();
            setState(() => _query = '');
          },
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _providers,
      builder: (BuildContext context, AsyncSnapshot<List<Map<String, dynamic>>> snapshot) {
        if (!snapshot.hasData) {
          return snapshot.hasError
              ? const Center(child: Text('Could not load source catalog.'))
              : const Center(child: CircularProgressIndicator());
        }
        final List<Map<String, dynamic>> providers =
            snapshot.data!.where(_matches).toList(growable: false);
        return CustomScrollView(
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[Color(0xFF38212A), Color(0xFF1A202B), Color(0xFF171B24)],
                    ),
                    border: Border.all(color: AppColors.outline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Row(
                        children: <Widget>[
                          Icon(Icons.bolt_rounded, color: AppColors.accentWarm, size: 18),
                          SizedBox(width: 7),
                          Text('DISCOVER SOURCES', style: TextStyle(
                            color: AppColors.accentWarm, fontSize: 11,
                            fontWeight: FontWeight.w800, letterSpacing: 1.3,
                          )),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text('One library.\nMultiple ways to watch.',
                        style: TextStyle(fontSize: 24, height: 1.12, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Text(
                        '${snapshot.data!.length} provider references • searchable integration catalog',
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _searchController,
                        onChanged: (String value) => setState(() => _query = value.trim()),
                        decoration: const InputDecoration(
                          hintText: 'Search providers, hosts or endpoints',
                          prefixIcon: Icon(Icons.search_rounded),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 48,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  children: <Widget>[
                    for (final (String, String) option in const <(String, String)>[
                      ('all', 'All sources'), ('api', 'API'), ('embed', 'Embed'),
                      ('scraping', 'Page based'), ('Live TV', 'Live TV'), ('Metadata', 'Metadata'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(option.$2),
                          selected: _filter == option.$1,
                          onSelected: (_) => setState(() => _filter = option.$1),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              sliver: providers.isEmpty
                  ? const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: Text('No matching sources found.')),
                      ),
                    )
                  : SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (BuildContext context, int index) {
                          final Map<String, dynamic> item = providers[index];
                          final String kind = '${item['kind']}';
                          final String state = '${item['state']}';
                          final List<String> urls = <String>[
                            if (item['base'] is String) item['base'] as String,
                            ...((item['related'] as List<dynamic>? ?? const <dynamic>[])
                                .whereType<String>()),
                          ];
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(17),
                              border: Border.all(color: AppColors.outline),
                            ),
                            child: ExpansionTile(
                              tilePadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
                              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                              leading: Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceRaised,
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Icon(_iconFor(kind), color: AppColors.accentWarm, size: 21),
                              ),
                              title: Text('${item['name']}', style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14,
                              )),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Wrap(
                                  spacing: 7,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: <Widget>[
                                    Text(_category(kind), style: const TextStyle(
                                      color: AppColors.accentWarm, fontSize: 9,
                                      fontWeight: FontWeight.w800, letterSpacing: 0.6,
                                    )),
                                    const Text('•', style: TextStyle(color: AppColors.textSecondary)),
                                    Text(state.replaceAll('-', ' '), style: TextStyle(
                                      color: _statusColor(state), fontSize: 10,
                                    )),
                                  ],
                                ),
                              ),
                              children: <Widget>[
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    state.replaceAll('-', ' '),
                                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                for (final String url in urls)
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: AppColors.background,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        Expanded(child: SelectableText(url,
                                          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary))),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          tooltip: 'Copy endpoint',
                                          icon: const Icon(Icons.copy_rounded, size: 17),
                                          onPressed: () => Clipboard.setData(ClipboardData(text: url)),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                        childCount: providers.length,
                      ),
                    ),
            ),
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(18, 0, 18, 28),
                child: Text(
                  'Catalog entries are not automatically playable. Some providers need an authorized account, documented API contract, episode resolver or provider-owned embed page. No proxy, DRM bypass or undocumented authentication is assumed.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 11, height: 1.45),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
