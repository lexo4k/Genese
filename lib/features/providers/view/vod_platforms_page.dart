import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dio/dio.dart';
import 'package:telaviva/core/config/app_config.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/data/repositories/tmdb_repository.dart';

/// Public VOD market directory transcribed from ANCINE's 2025 Panorama.
/// Presence in this directory means the service was observed in Brazil; it
/// does not grant TelaViva permission to embed or redistribute its streams.
class VodPlatform {
  const VodPlatform(this.name, {required this.brazilian});

  final String name;
  final bool brazilian;
}

abstract final class VodPlatformDirectory {
  static const sourceUrl =
      'https://www.gov.br/ancine/pt-br/oca/publicacoes/mercado-audiovisual-brasileiro/vod/panorama-vod-2025.pdf';

  static const platforms = <VodPlatform>[
    VodPlatform('99 Media', brazilian: false),
    VodPlatform('Adrenalina Pura', brazilian: true),
    VodPlatform('ALTBalaji', brazilian: false),
    VodPlatform('Amazon Prime Video', brazilian: false),
    VodPlatform('AmazôniaFLIX', brazilian: true),
    VodPlatform('Anime Onegai', brazilian: false),
    VodPlatform('Apple TV+', brazilian: false),
    VodPlatform('Apple TV', brazilian: false),
    VodPlatform('Aquarius', brazilian: true),
    VodPlatform('Arte1 Play', brazilian: true),
    VodPlatform('Belas Artes À La Carte', brazilian: true),
    VodPlatform('Bombozila', brazilian: true),
    VodPlatform('BOOH!', brazilian: true),
    VodPlatform('Box Brazil Play', brazilian: true),
    VodPlatform('Brasiliana TV', brazilian: true),
    VodPlatform('Canela.TV', brazilian: false),
    VodPlatform('Cardume', brazilian: true),
    VodPlatform('Cindie', brazilian: false),
    VodPlatform('Cine Humberto Mauro Mais', brazilian: true),
    VodPlatform('CINE.AR PLAY', brazilian: false),
    VodPlatform('Cinemateca Pernambucana', brazilian: true),
    VodPlatform('Claro TV+', brazilian: false),
    VodPlatform('Claro Video', brazilian: false),
    VodPlatform('Crunchyroll', brazilian: false),
    VodPlatform('Cultpix', brazilian: false),
    VodPlatform('CultSP Play', brazilian: true),
    VodPlatform('Curiosity Stream', brazilian: false),
    VodPlatform('Curta!On', brazilian: true),
    VodPlatform('DaFilms', brazilian: false),
    VodPlatform('Darkflix+', brazilian: true),
    VodPlatform('Dekkoo', brazilian: false),
    VodPlatform('Demand Africa', brazilian: false),
    VodPlatform('Diamond Films', brazilian: false),
    VodPlatform('Disney+', brazilian: false),
    VodPlatform('DOCSVILLE', brazilian: false),
    VodPlatform('Embaúba Play', brazilian: true),
    VodPlatform('Filmbox+', brazilian: false),
    VodPlatform('Filmelier+', brazilian: true),
    VodPlatform('Filmicca', brazilian: true),
    VodPlatform('Filmzie', brazilian: false),
    VodPlatform('FlixOlé', brazilian: false),
    VodPlatform('Globoplay', brazilian: true),
    VodPlatform('GuideDoc', brazilian: false),
    VodPlatform('HENRI', brazilian: false),
    VodPlatform('History Hit', brazilian: false),
    VodPlatform('Hoichoi', brazilian: false),
    VodPlatform('IndieFlix', brazilian: false),
    VodPlatform('iQIYI', brazilian: false),
    VodPlatform('Itaú Cultural Play', brazilian: true),
    VodPlatform('IWantTFC', brazilian: false),
    VodPlatform('Kidoodle.TV', brazilian: false),
    VodPlatform('KOCOWA+', brazilian: false),
    VodPlatform('KweliTV', brazilian: false),
    VodPlatform('Libreflix', brazilian: true),
    VodPlatform('Lionsgate+', brazilian: false),
    VodPlatform('Looke', brazilian: true),
    VodPlatform('MagellanTV', brazilian: false),
    VodPlatform('Marquee TV', brazilian: false),
    VodPlatform('Max', brazilian: false),
    VodPlatform('Means TV', brazilian: false),
    VodPlatform('Mercado Play', brazilian: false),
    VodPlatform('MGM+', brazilian: false),
    VodPlatform('MINASplay', brazilian: true),
    VodPlatform('MovieSaints', brazilian: false),
    VodPlatform('MUBI', brazilian: false),
    VodPlatform('Nebula', brazilian: false),
    VodPlatform('Netflix', brazilian: false),
    VodPlatform('NetMovies', brazilian: true),
    VodPlatform('OCULTO.TV', brazilian: false),
    VodPlatform('Oldflix', brazilian: true),
    VodPlatform('OnDemandKorea', brazilian: false),
    VodPlatform('Paramount+', brazilian: false),
    VodPlatform('PlayPlus', brazilian: true),
    VodPlatform('Plex', brazilian: false),
    VodPlatform('Pluto TV', brazilian: false),
    VodPlatform('Porta Curtas', brazilian: true),
    VodPlatform('Rakuten Viki', brazilian: false),
    VodPlatform('Reel Short', brazilian: false),
    VodPlatform('Reserva Imovision', brazilian: true),
    VodPlatform('Retina Latina', brazilian: false),
    VodPlatform('Revry', brazilian: false),
    VodPlatform('SBT Videos', brazilian: true),
    VodPlatform('Selecta TV', brazilian: false),
    VodPlatform('ShemarooMe', brazilian: false),
    VodPlatform('Simply South', brazilian: false),
    VodPlatform('Sky+', brazilian: false),
    VodPlatform('Sony One', brazilian: false),
    VodPlatform('Spcine Play', brazilian: true),
    VodPlatform('Tamanduá TV', brazilian: true),
    VodPlatform('Telecine', brazilian: true),
    VodPlatform('Todesplay', brazilian: true),
    VodPlatform('Toon Goggles', brazilian: false),
    VodPlatform('Troma NOW!', brazilian: false),
    VodPlatform('TV Brasil Play', brazilian: true),
    VodPlatform('TV Caiçara', brazilian: true),
    VodPlatform('TVN Play', brazilian: false),
    VodPlatform('Umbra', brazilian: false),
    VodPlatform('Univer Video', brazilian: true),
    VodPlatform('Universal+', brazilian: false),
    VodPlatform('UOL Play', brazilian: true),
    VodPlatform('Viddsee', brazilian: false),
    VodPlatform('Vivo Play', brazilian: false),
    VodPlatform('Watch', brazilian: true),
    VodPlatform('WOW Presents Plus', brazilian: false),
    VodPlatform('YouTube', brazilian: false),
    VodPlatform('Zee5', brazilian: false),
  ];
}

/// The directory is deliberately labelled as a market inventory, not as a
/// list of active playback integrations.
class VodPlatformsPage extends StatefulWidget {
  const VodPlatformsPage({super.key});

  @override
  State<VodPlatformsPage> createState() => _VodPlatformsPageState();
}

class _VodPlatformsPageState extends State<VodPlatformsPage> {
  final _search = TextEditingController();
  bool _brazilianOnly = false;
  bool _availabilityLoaded = false;
  Set<String> _listedByAvailabilityApi = {};
  List<Map<String, dynamic>> _partnerStatus = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAvailability());
  }

  Future<void> _loadAvailability() async {
    try {
      final repository = context.read<TmdbRepository>();
      final results = await Future.wait([
        repository.watchProviders(MediaType.movie, 'BR'),
        repository.watchProviders(MediaType.tv, 'BR'),
      ]);
      final origin = AppConfig.mediaSourceBaseUrl.trim().replaceAll(RegExp(r'/+      if (!mounted) return;
      setState(() {
        _listedByAvailabilityApi = results
            .expand((providers) => providers)
            .map((provider) => provider.name.trim().toLowerCase())
            .toSet();
        _availabilityLoaded = true;
        _partnerStatus = partnerStatus;
      });
    } on Object {
      if (mounted) setState(() => _availabilityLoaded = true);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final entries = VodPlatformDirectory.platforms.where((platform) {
      if (_brazilianOnly && !platform.brazilian) return false;
      return query.isEmpty || platform.name.toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Scaffold(
      backgroundColor: const Color(0xFF0A0B0D),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'FONTES E PLATAFORMAS',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: const Color(0xFFE3B45B),
                            letterSpacing: 1.8,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Panorama de serviços',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${VodPlatformDirectory.platforms.length} serviços identificados no levantamento ANCINE 2025. '
                      'A lista inclui plataformas nacionais e internacionais.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.white70,
                            height: 1.45,
                          ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Buscar plataforma',
                        hintStyle: const TextStyle(color: Colors.white54),
                        prefixIcon: const Icon(Icons.search, color: Colors.white60),
                        filled: true,
                        fillColor: const Color(0xFF17191D),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilterChip(
                      label: const Text('Somente brasileiras'),
                      selected: _brazilianOnly,
                      onSelected: (value) => setState(() => _brazilianOnly = value),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'INTEGRAÇÕES DE REPRODUÇÃO',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: const Color(0xFFE3B45B),
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 8),
                    ...['sofast', 'o2play'].map((id) {
                      final matches = _partnerStatus.where((item) => item['provider'] == id).toList(growable: false);
                      final status = matches.isEmpty ? null : matches.first;
                      final feedReady = status?['feedConfigured'] == true;
                      final playbackReady = status?['playbackConfigured'] == true;
                      final imported = status?['importedTitles'] as int? ?? 0;
                      final playable = status?['playableFreeTitles'] as int? ?? 0;
                      final connected = feedReady && playbackReady;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: const Color(0xFF15171A),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF292C31)),
                        ),
                        child: Row(
                          children: [
                            Icon(connected ? Icons.check_circle : Icons.link_off,
                                color: connected ? const Color(0xFF55C58A) : Colors.white54),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(id == 'sofast' ? 'SoFast' : 'O2 Play',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 3),
                                  Text(
                                    status == null
                                        ? 'STATUS INDISPONÍVEL'
                                        : connected
                                            ? '$imported títulos importados · $playable reproduzíveis sem assinatura'
                                            : feedReady
                                                ? 'FEED CONFIGURADO · CDN PENDENTE'
                                                : playbackReady
                                                    ? 'CDN CONFIGURADA · FEED PENDENTE'
                                                    : 'AGUARDANDO CREDENCIAIS E FEED OFICIAL',
                                    style: const TextStyle(color: Colors.white60, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            Text(connected ? 'CONECTADA' : 'PENDENTE',
                                style: TextStyle(
                                  color: connected ? const Color(0xFF55C58A) : Colors.white38,
                                  fontSize: 9,
                                  letterSpacing: .5,
                                )),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF191A1E),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFF393B40)),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline, color: Color(0xFFE3B45B)),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'A presença nesta lista não significa que a plataforma já esteja conectada ao TelaViva nem libera seus vídeos. Cada serviço exige integração própria e autorização de reprodução. As fontes atuais do TelaViva permanecem preservadas.',
                              style: TextStyle(color: Colors.white70, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${entries.length} plataformas',
                      style: const TextStyle(color: Colors.white54),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
              sliver: SliverList.separated(
                itemCount: entries.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final platform = entries[index];
                  final isListed = _listedByAvailabilityApi.contains(
                    platform.name.toLowerCase(),
                  );
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    decoration: BoxDecoration(
                      color: const Color(0xFF15171A),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF292C31)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          platform.brazilian ? Icons.flag_rounded : Icons.public_rounded,
                          size: 18,
                          color: platform.brazilian
                              ? const Color(0xFF55C58A)
                              : Colors.white54,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            platform.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              platform.brazilian ? 'BR' : 'INT',
                              style: const TextStyle(
                                color: Colors.white38,
                                fontSize: 11,
                                letterSpacing: 1,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              !_availabilityLoaded
                                  ? 'CONSULTANDO'
                                  : isListed
                                      ? 'NO AGREGADOR'
                                      : 'SEM DADO',
                              style: TextStyle(
                                color: isListed
                                    ? const Color(0xFF55C58A)
                                    : Colors.white38,
                                fontSize: 9,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
), '');
      List<Map<String, dynamic>> partnerStatus = const [];
      if (origin.isNotEmpty) {
        try {
          final response = await Dio(BaseOptions(
            baseUrl: origin,
            connectTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 8),
            headers: const {'accept': 'application/json'},
          )).get<Map<String, dynamic>>('/v1/partners/status');
          final providers = response.data?['providers'];
          if (providers is List) {
            partnerStatus = providers.whereType<Map<String, dynamic>>().toList(growable: false);
          }
        } on Object {
          // A status endpoint failure must not hide the market directory.
        }
      }
      if (!mounted) return;
      setState(() {
        _listedByAvailabilityApi = results
            .expand((providers) => providers)
            .map((provider) => provider.name.trim().toLowerCase())
            .toSet();
        _availabilityLoaded = true;
      });
    } on Object {
      if (mounted) setState(() => _availabilityLoaded = true);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final entries = VodPlatformDirectory.platforms.where((platform) {
      if (_brazilianOnly && !platform.brazilian) return false;
      return query.isEmpty || platform.name.toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Scaffold(
      backgroundColor: const Color(0xFF0A0B0D),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'FONTES E PLATAFORMAS',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: const Color(0xFFE3B45B),
                            letterSpacing: 1.8,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Panorama de serviços',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${VodPlatformDirectory.platforms.length} serviços identificados no levantamento ANCINE 2025. '
                      'A lista inclui plataformas nacionais e internacionais.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Colors.white70,
                            height: 1.45,
                          ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Buscar plataforma',
                        hintStyle: const TextStyle(color: Colors.white54),
                        prefixIcon: const Icon(Icons.search, color: Colors.white60),
                        filled: true,
                        fillColor: const Color(0xFF17191D),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilterChip(
                      label: const Text('Somente brasileiras'),
                      selected: _brazilianOnly,
                      onSelected: (value) => setState(() => _brazilianOnly = value),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF191A1E),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFF393B40)),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline, color: Color(0xFFE3B45B)),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'A presença nesta lista não significa que a plataforma já esteja conectada ao TelaViva nem libera seus vídeos. Cada serviço exige integração própria e autorização de reprodução. As fontes atuais do TelaViva permanecem preservadas.',
                              style: TextStyle(color: Colors.white70, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${entries.length} plataformas',
                      style: const TextStyle(color: Colors.white54),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
              sliver: SliverList.separated(
                itemCount: entries.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final platform = entries[index];
                  final isListed = _listedByAvailabilityApi.contains(
                    platform.name.toLowerCase(),
                  );
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    decoration: BoxDecoration(
                      color: const Color(0xFF15171A),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF292C31)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          platform.brazilian ? Icons.flag_rounded : Icons.public_rounded,
                          size: 18,
                          color: platform.brazilian
                              ? const Color(0xFF55C58A)
                              : Colors.white54,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            platform.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              platform.brazilian ? 'BR' : 'INT',
                              style: const TextStyle(
                                color: Colors.white38,
                                fontSize: 11,
                                letterSpacing: 1,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              !_availabilityLoaded
                                  ? 'CONSULTANDO'
                                  : isListed
                                      ? 'NO AGREGADOR'
                                      : 'SEM DADO',
                              style: TextStyle(
                                color: isListed
                                    ? const Color(0xFF55C58A)
                                    : Colors.white38,
                                fontSize: 9,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
