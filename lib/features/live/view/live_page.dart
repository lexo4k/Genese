import 'package:flutter/material.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/embed/web_embed.dart';
import 'package:telaviva/shell/view/page_padding.dart';
import 'package:url_launcher/url_launcher.dart';

class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LiveChannel {
  const _LiveChannel({
    required this.name,
    required this.description,
    required this.channelId,
    required this.youtubeUrl,
  });

  final String name;
  final String description;
  final String channelId;
  final String youtubeUrl;

  String get embedUrl =>
      'https://www.youtube.com/embed/live_stream?channel=$channelId&autoplay=0';
}

const _channels = [
  _LiveChannel(
    name: 'CazéTV',
    description: 'Futebol e grandes eventos esportivos ao vivo, quando houver transmissão.',
    channelId: 'UCZiYbVptd3PVPf4f6eR6UaQ',
    youtubeUrl: 'https://www.youtube.com/@CazeTV/live',
  ),
  _LiveChannel(
    name: 'ge tv',
    description: 'Programação esportiva e transmissões oficiais disponíveis no canal.',
    channelId: 'UCgCKagVhzGnZcuP9bSMgMCg',
    youtubeUrl: 'https://www.youtube.com/@getv/live',
  ),
];

class _LivePageState extends State<LivePage> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final channel = _channels[_selected];

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: PagePadding(
            vertical: Insets.xl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: Insets.xl),
                const Text('TELA VIVA AO VIVO', style: TextStyle(
                  color: AppColors.lamp,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                )),
                const SizedBox(height: Insets.sm),
                Text(
                  'Esporte ao vivo',
                  style: AppTypography.displayStyle(size: 34),
                ),
                const SizedBox(height: Insets.xs),
                Text(
                  'Transmissões oficiais e gratuitas dos canais parceiros no YouTube.',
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
                    for (var i = 0; i < _channels.length; i++)
                      ChoiceChip(
                        label: Text(_channels[i].name),
                        selected: _selected == i,
                        onSelected: (_) => setState(() => _selected = i),
                        selectedColor: AppColors.lamp,
                        backgroundColor: AppColors.soot,
                        labelStyle: AppTypography.bodyStyle(
                          size: 13,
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
                      aspectRatio: 16 / 9,
                      child: WebEmbed(url: channel.embedUrl),
                    ),
                  ),
                ),
                const SizedBox(height: Insets.md),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.lamp,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: Insets.sm),
                    Expanded(
                      child: Text(
                        channel.name,
                        style: AppTypography.bodyStyle(
                          size: 16,
                          weight: 700,
                          color: AppColors.emulsion,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse(channel.youtubeUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: const Text('Abrir canal'),
                    ),
                  ],
                ),
                const SizedBox(height: Insets.xs),
                Text(
                  channel.description,
                  style: AppTypography.bodyStyle(
                    size: 13,
                    color: AppColors.screenDim,
                  ),
                ),
                const SizedBox(height: Insets.md),
                Text(
                  'O player mostra a transmissão quando o canal está ao vivo. '
                  'Se não houver evento ativo ou o canal limitar a incorporação, '
                  'use “Abrir canal” para assistir na página oficial.',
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
