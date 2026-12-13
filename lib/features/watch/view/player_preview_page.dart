import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:telaviva/core/widgets/embed/web_embed.dart';

/// A real HLS playback preview using an openly published test stream.
/// This validates the TelaViva playback surface, not commercial catalogue rights.
class PlayerPreviewPage extends StatelessWidget {
  const PlayerPreviewPage({super.key});

  static const _demoStream =
      'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8';

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      backgroundColor: const Color(0xFF08090B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101215),
        foregroundColor: Colors.white,
        title: const Text('Player TelaViva'),
        leading: IconButton(
          tooltip: 'Voltar',
          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2B2416),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: const Color(0xFF8D7440)),
                          ),
                          child: const Text(
                            'PRÉVIA TÉCNICA',
                            style: TextStyle(
                              color: Color(0xFFE8CC8D),
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                        const Spacer(),
                        const Icon(Icons.hd_rounded, color: Color(0xFFE8CC8D)),
                        const SizedBox(width: 6),
                        const Text(
                          'HLS adaptativo',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Sua experiência de reprodução.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: width < 600 ? 25 : 34,
                        fontWeight: FontWeight.w800,
                        height: 1.12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'O vídeo abre dentro do player do TelaViva. Use os controles para testar reprodução, avanço, retrocesso, volume, qualidade, áudio, legendas e tela cheia quando essas faixas forem oferecidas pela transmissão.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 22),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: WebEmbed(url: _demoStream),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Row(
                      children: [
                        Icon(Icons.check_circle_outline,
                            color: Color(0xFFE8CC8D), size: 18),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Player próprio do TelaViva · transmissão HLS de demonstração',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: const Color(0xFF15181B),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF303438)),
                      ),
                      child: const Text(
                        'Este vídeo é apenas uma amostra pública de teste técnico. Ele não representa o catálogo licenciado do TelaViva. As opções de áudio, legenda e qualidade dependem das faixas que a transmissão de demonstração disponibiliza.',
                        style: TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
