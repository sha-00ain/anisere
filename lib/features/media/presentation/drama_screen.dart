import 'package:anisere/core/network/api_exception.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/core/widgets/error_view.dart';
import 'package:anisere/core/widgets/tmdb_key_dialog.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/media/presentation/details_screen.dart';
import 'package:anisere/features/media/presentation/widgets/media_card.dart';
import 'package:anisere/features/media/presentation/widgets/media_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A drama country: its TMDB origin-country code and its name in the app.
typedef _DramaCountry = ({String code, String label, String title});

const List<_DramaCountry> _countries = <_DramaCountry>[
  (code: 'KR', label: 'K-Drama', title: 'Korean Drama'),
  (code: 'CN', label: 'C-Drama', title: 'Chinese Drama'),
  (code: 'JP', label: 'J-Drama', title: 'Japanese Drama'),
  (code: 'TH', label: 'Thai', title: 'Thai Drama'),
  (code: 'TR', label: 'Turkish', title: 'Turkish Drama'),
  (code: 'PK', label: 'P-Drama', title: 'Pakistani Drama'),
  (code: 'IN', label: 'Indian', title: 'Indian Drama'),
];

/// Dramas by country. "All" shows a row per country, a country chip shows all of its dramas.
class DramaScreen extends ConsumerStatefulWidget {
  const DramaScreen({super.key});

  @override
  ConsumerState<DramaScreen> createState() => _DramaScreenState();
}

class _DramaScreenState extends ConsumerState<DramaScreen> {
  /// The chosen country code, or null for "All".
  String? _selected;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Drama')),
      body: Column(
        children: <Widget>[
          const TmdbKeyBanner(),
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              children: <Widget>[
                _chip('All', null),
                for (final _DramaCountry country in _countries) _chip(country.label, country.code),
              ],
            ),
          ),
          Expanded(
            child: _selected == null
                ? ListView.builder(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: _countries.length,
                    itemBuilder: (BuildContext context, int index) =>
                        _CountryRow(country: _countries[index]),
                  )
                : _CountryGrid(code: _selected!),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, String? code) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: _selected == code,
        onSelected: (_) => setState(() => _selected = code),
      ),
    );
  }
}

class _CountryRow extends ConsumerWidget {
  const _CountryRow({required this.country});

  final _DramaCountry country;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FutureProvider<List<MediaModel>> provider = dramaByCountryProvider(country.code);
    return MediaSection(
      title: country.title,
      items: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      onTap: (MediaModel media) => openDetails(context, media),
    );
  }
}

class _CountryGrid extends ConsumerWidget {
  const _CountryGrid({required this.code});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FutureProvider<List<MediaModel>> provider = dramaByCountryProvider(code);
    return ref.watch(provider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (Object error, StackTrace stackTrace) =>
              ErrorView(message: describeError(error), onRetry: () => ref.invalidate(provider)),
          data: (List<MediaModel> items) {
            if (items.isEmpty) {
              return const Center(
                child: Text('No dramas found.', style: TextStyle(color: AppColors.textSecondary)),
              );
            }
            return GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 150,
                mainAxisExtent: 290,
                crossAxisSpacing: 12,
                mainAxisSpacing: 8,
              ),
              itemCount: items.length,
              itemBuilder: (BuildContext context, int index) => Align(
                alignment: Alignment.topCenter,
                child: MediaCard(
                  media: items[index],
                  onTap: () => openDetails(context, items[index]),
                ),
              ),
            );
          },
        );
  }
}
