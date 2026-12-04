import 'package:flutter/material.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/embed/web_embed.dart';
import 'package:telaviva/shell/view/page_padding.dart';
import 'package:url_launcher/url_launcher.dart';

class FreeStreamingPage extends StatefulWidget {
  const FreeStreamingPage({super.key});

  @override
  State<FreeStreamingPage> createState() => _FreeStreamingPageState();
}

class _FreeService {
  const _FreeService({
    required this.name,
    required this.description,
    required this.url,
    required this.access,
  });

  final String name;
  final String description;
  final String url;
  final String access;
}

const _services = [
  _FreeService(
    name: 'Pluto TV',
    description: 'Filmes, séries e canais ao vivo gratuitos com anúncios.',
    url: 'https://pluto.tv/br/live-tv',
    access: 'Grátis · anúncios',
  ),
  _FreeService(
    name: 'Plex',
    description: 'Filmes, séries e canais gratuitos; alguns títulos podem variar por região.',
    url: 'https://watch.plex.tv/',
    access: 'Grátis · conta opcional',
  ),
  _FreeService(
    name: 'Mercado Play',
    description: 'Filmes e séries gratuitos disponíveis no catálogo do Mercado Livre.',
    url: 'https://play.mercadolivre.com.br/',
    access: 'Grátis · conta Mercado Livre',
  ),
  _FreeService(
    name: 'Globoplay',
    description: 'A área gratuita e os canais abertos disponíveis para sua região.',
    url: 'https://globoplay.globo.com/',
    access: 'Parte grátis · conta Globo',
  ),
  _FreeService(
    name: 'Tela Brasil',
    description: 'Cinema brasileiro gratuito da plataforma pública; requer conta gov.br.',
    url: 'https://telabrasil.cultura.gov.br/',
    access: 'Grátis · gov.br',
  ),
  _FreeService(
    name: 'Libreflix',
    description: 'Produções independentes e obras de livre exibição.',
    url: 'https://libreflix.org/',
    access: 'Grátis',
  ),
];

class _FreeStreamingPageState extends State<FreeStreamingPage> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final service = _services[_selected];

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: PagePadding(
            vertical: Insets.xl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: Insets.xl),
                const Text(
                  'TELA VIVA · CATÁLOGOS GRATUITOS',
                  style: TextStyle(
                    color: AppColors.lamp,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.8,
                  ),
                ),
                const SizedBox(height: Insets.sm),
                Text('Assistir grátis', style: AppTypography.displayStyle(size: 34)),
                const SizedBox(height: Insets.xs),
                Text(
                  'Acesse serviços oficiais de filmes, séries e TV. Cada catálogo mantém seu próprio login, anúncios e disponibilidade.',
                  style: AppTypography.bodyStyle(
                    size: 14,
                    color: AppColors.screenDim,
                  ),
                ),
                const SizedBox(height: Insets.lg),
                Wrap(
                  spacing: Insets.sm,
                  runSpacing: Insets.sm,
                  children: [
                    for (var i = 0; i < _services.length; i++)
                      ChoiceChip(
                        label: Text(_services[i].name),
                        selected: _selected == i,
                        onSelected: (_) => setState(() => _selected = i),
                        selectedColor: AppColors.lamp,
                        backgroundColor: AppColors.soot,
                        labelStyle: AppTypography.bodyStyle(
                          size: 12,
                          weight: 600,
                          color: _selected == i
                              ? AppColors.ink
                              : AppColors.screen,
                        ),
                        side: BorderSide(
                          color: _selected == i
                              ? AppColors.lamp
                              : AppColors.ash,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: Insets.md),
                ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.lg),
                  child: ColoredBox(
                    color: Colors.black,
                    child: AspectRatio(
                      aspectRatio: 16 / 10,
                      child: WebEmbed(url: service.url),
                    ),
                  ),
                ),
                const SizedBox(height: Insets.md),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            service.name,
                            style: AppTypography.bodyStyle(
                              size: 17,
                              weight: 700,
                              color: AppColors.emulsion,
                            ),
                          ),
                          const SizedBox(height: Insets.xs),
                          Text(
                            service.access,
                            style: AppTypography.bodyStyle(
                              size: 12,
                              color: AppColors.lamp,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse(service.url),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 17),
                      label: const Text('Abrir serviço'),
                    ),
                  ],
                ),
                const SizedBox(height: Insets.sm),
                Text(
                  service.description,
                  style: AppTypography.bodyStyle(
                    size: 13,
                    color: AppColors.screenDim,
                  ),
                ),
                const SizedBox(height: Insets.md),
                Text(
                  'A reprodução depende do serviço, da região e do login exigido. '
                  'Se o site bloquear a janela incorporada, toque em “Abrir serviço”. '
                  'A TelaViva não hospeda nem redistribui esses vídeos.',
                  style: AppTypography.bodyStyle(
                    size: 12,
                    color: AppColors.screenDim,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
