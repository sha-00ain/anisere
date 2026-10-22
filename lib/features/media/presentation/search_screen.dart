import 'dart:async';

import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/media/application/media_providers.dart';
import 'package:anisere/features/media/domain/media_model.dart';
import 'package:anisere/features/media/presentation/details_screen.dart';
import 'package:anisere/features/media/presentation/widgets/media_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  static const Duration _debounceDelay = Duration(milliseconds: 450);
  static const int _minQueryLength = 2;

  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(_debounceDelay, () {
      if (!mounted) {
        return;
      }
      setState(() => _query = value.trim());
    });
  }

  String _titleFor(MediaType type) {
    switch (type) {
      case MediaType.movie:
        return 'Movies';
      case MediaType.series:
        return 'TV Series';
      case MediaType.anime:
        return 'Anime';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          onChanged: _onChanged,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Search movies, series, anime',
            border: InputBorder.none,
          ),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_query.length < _minQueryLength) {
      return const Center(
        child: Text(
          'Type at least 2 characters to search.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    }
    return ListView(
      children: <Widget>[
        for (final MediaType type in const <MediaType>[
          MediaType.movie,
          MediaType.series,
          MediaType.anime,
        ])
          MediaSection(
            title: _titleFor(type),
            items: ref.watch(searchResultsProvider((type: type, query: _query))),
            onRetry: () => ref.invalidate(searchResultsProvider((type: type, query: _query))),
            onTap: (MediaModel media) => openDetails(context, media),
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}
