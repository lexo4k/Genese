import 'package:flutter/material.dart';
import 'package:telaviva/core/widgets/state_views.dart';
import 'package:go_router/go_router.dart';

class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key});

  @override
  Widget build(BuildContext context) {
    return EmptyView(
      eyebrow: 'Página não encontrada',
      icon: Icons.videocam_off_outlined,
      message:
          "Esta página não está no catálogo. O endereço pode ter sido "
          'alterado ou o título pode ter sido removido do TMDB.',
      action: FilledButton(
        onPressed: () => context.go('/'),
        child: const Text('Voltar ao início'),
      ),
    );
  }
}
