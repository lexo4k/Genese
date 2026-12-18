import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/media_grid.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/data/repositories/tmdb_repository.dart';

class AdultCatalogView extends StatefulWidget {
  const AdultCatalogView({required this.onChangePin, super.key});
  final VoidCallback onChangePin;

  @override
  State<AdultCatalogView> createState() => _AdultCatalogViewState();
}

class _AdultCatalogViewState extends State<AdultCatalogView> {
  final _search = TextEditingController();
  MediaType _type = MediaType.movie;
  String _query = '';
  late Future<MediaPage> _results;

  @override
  void initState() {
    super.initState();
    _results = context.read<TmdbRepository>().adultCatalog(_type);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _load() {
    final repository = context.read<TmdbRepository>();
    setState(() {
      _results = _query.isEmpty
          ? repository.adultCatalog(_type)
          : repository.adultCatalog(_type, query: _query);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.lg, Insets.lg, Insets.md),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text('TELAVIVA +18', style: TextStyle(
                            color: AppColors.lamp, fontSize: 12,
                            fontWeight: FontWeight.w800, letterSpacing: 2.2,
                          )),
                        ),
                        TextButton.icon(
                          onPressed: widget.onChangePin,
                          icon: const Icon(Icons.lock_reset_rounded, size: 17),
                          label: const Text('Alterar PIN'),
                        ),
                      ],
                    ),
                    const SizedBox(height: Insets.xs),
                    Text('Área reservada', style: AppTypography.displayStyle(size: 28)),
                    const SizedBox(height: Insets.md),
                    TextField(
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (value) {
                        _query = value.trim();
                        _load();
                      },
                      decoration: InputDecoration(
                        hintText: 'Buscar títulos nesta área',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: IconButton(
                          tooltip: 'Limpar busca',
                          onPressed: () {
                            _search.clear();
                            _query = '';
                            _load();
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: Insets.md),
                    SegmentedButton<MediaType>(
                      segments: const [
                        ButtonSegment(value: MediaType.movie, label: Text('Filmes'), icon: Icon(Icons.movie_outlined)),
                        ButtonSegment(value: MediaType.tv, label: Text('Séries'), icon: Icon(Icons.tv_outlined)),
                      ],
                      selected: {_type},
                      onSelectionChanged: (value) {
                        _type = value.first;
                        _load();
                      },
                    ),
                    const SizedBox(height: Insets.md),
                    const Text(
                      'Esta área mostra somente conteúdo adulto explícito cadastrado por uma fonte autorizada. Títulos comuns classificados apenas como 18+ não entram aqui.',
                      style: TextStyle(color: AppColors.screenDim, height: 1.45),
                    ),
                  ],
                ),
              ),
            ),
            FutureBuilder<MediaPage>(
              future: _results,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(Insets.xl),
                        child: Text(
                          'Não foi possível carregar este catálogo. Verifique a conexão e tente novamente.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.screenDim),
                        ),
                      ),
                    ),
                  );
                }
                final items = snapshot.data?.items
                    .where((item) => item.posterPath != null)
                    .toList() ?? const [];
                if (items.isEmpty) {
                  return const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: Text('Nenhum conteúdo adulto explícito e autorizado foi encontrado. O catálogo só será preenchido quando uma fonte própria e licenciada estiver configurada.')),
                  );
                }
                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg, Insets.xxl),
                  sliver: MediaGridSliver(
                    items: items,
                    onSelect: (item) => context.push('/title/${item.type.wire}/${item.id}'),
                  ),
                );
              },
            ),
          ],
        ),
    );
  }
}