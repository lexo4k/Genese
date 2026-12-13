import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/wordmark.dart';

/// Transparent plan comparison. Prices are proposals only until a payment
/// provider and commercial content rights are configured.
class PlansPage extends StatelessWidget {
  const PlansPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.emulsion,
        title: const Wordmark(size: 20),
        actions: [
          TextButton(
            onPressed: () => context.go('/account'),
            child: const Text('Minha conta'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Insets.md, Insets.xl, Insets.md, Insets.xxxl),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'ESCOLHA COMO ASSISTIR',
                  style: AppTypography.monoStyle(
                    size: 11,
                    letterSpacing: 2.4,
                    color: AppColors.lamp,
                  ),
                ),
                const SizedBox(height: Insets.md),
                Text(
                  'Entre na sua próxima história.',
                  textAlign: TextAlign.center,
                  style: AppTypography.displayStyle(size: 32),
                ),
                const SizedBox(height: Insets.sm),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Text(
                    'Planos pensados para uma experiência simples, com reprodução sem interrupções publicitárias e acesso nos seus dispositivos.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyStyle(
                      size: 15,
                      color: AppColors.screenDim,
                    ),
                  ),
                ),
                const SizedBox(height: Insets.xl),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 720;
                    final cards = [
                      _PlanCard(
                        name: 'Acesso inicial',
                        price: 'Grátis',
                        period: '7 dias de teste',
                        description: 'Conheça o TelaViva antes de escolher um plano.',
                        features: const [
                          'Conta individual',
                          'Catálogo disponível no período',
                          'Acesso pelo celular e navegador',
                          'Sem cartão no cadastro',
                        ],
                        action: 'Criar conta grátis',
                        onPressed: () => context.go('/account'),
                      ),
                      _PlanCard(
                        name: 'Premium',
                        price: 'R\$ 19,90',
                        period: 'por mês · preço sugerido',
                        description: 'A experiência principal do TelaViva.',
                        featured: true,
                        features: const [
                          'Experiência sem anúncios no player',
                          'Celular, navegador e TV compatível',
                          'Minha lista e continuar assistindo',
                          'Áudio e legendas quando disponíveis',
                          'Novidades e recomendações',
                        ],
                        action: 'Tenho interesse',
                        onPressed: () => _showAvailability(context),
                      ),
                      _PlanCard(
                        name: 'Família',
                        price: 'R\$ 29,90',
                        period: 'por mês · preço sugerido',
                        description: 'Uma conta para diferentes pessoas da casa.',
                        features: const [
                          'Tudo do Premium',
                          'Perfis individuais',
                          'Perfil infantil e controle parental',
                          'Mais telas simultâneas',
                          'Preferências separadas por perfil',
                        ],
                        action: 'Tenho interesse',
                        onPressed: () => _showAvailability(context),
                      ),
                    ];

                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < cards.length; i++) ...[
                            if (i > 0) const SizedBox(width: Insets.md),
                            Expanded(child: cards[i]),
                          ],
                        ],
                      );
                    }
                    return Column(
                      children: [
                        for (var i = 0; i < cards.length; i++) ...[
                          if (i > 0) const SizedBox(height: Insets.md),
                          cards[i],
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: Insets.xl),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(Insets.lg),
                  decoration: BoxDecoration(
                    color: AppColors.soot,
                    borderRadius: BorderRadius.circular(Radii.lg),
                    border: Border.all(color: AppColors.ash),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.shield_outlined, color: AppColors.lamp, size: 27),
                      const SizedBox(height: Insets.sm),
                      Text(
                        'TelaViva Shield',
                        style: AppTypography.displayStyle(size: 20),
                      ),
                      const SizedBox(height: Insets.xs),
                      Text(
                        'Proteção contra pop-ups, redirecionamentos e scripts externos indesejados na experiência de reprodução. Anúncios incorporados diretamente no fluxo de vídeo dependem da fonte e não podem ser removidos por um filtro do navegador.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyStyle(
                          size: 13,
                          color: AppColors.screenDim,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Insets.lg),
                Text(
                  'Transparência: os valores Premium e Família são propostas de preço, não cobranças ativas. A contratação só será habilitada após integração e testes do meio de pagamento, definição dos direitos comerciais do catálogo e publicação das condições da assinatura. O teste grátis atual permanece sujeito às regras da conta.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyStyle(
                    size: 11,
                    color: AppColors.screenDim,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static void _showAvailability(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.soot,
        title: const Text('Assinaturas em preparação'),
        content: const Text(
          'Os planos pagos ainda não recebem cobranças. Estamos preparando o catálogo comercial e a integração segura de pagamentos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Entendi'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              context.go('/account');
            },
            child: const Text('Criar conta'),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.name,
    required this.price,
    required this.period,
    required this.description,
    required this.features,
    required this.action,
    required this.onPressed,
    this.featured = false,
  });

  final String name;
  final String price;
  final String period;
  final String description;
  final List<String> features;
  final String action;
  final VoidCallback onPressed;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Insets.md),
      decoration: BoxDecoration(
        color: AppColors.soot,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(
          color: featured ? AppColors.lamp.withValues(alpha: 0.75) : AppColors.ash,
          width: featured ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (featured)
            Padding(
              padding: const EdgeInsets.only(bottom: Insets.sm),
              child: Text(
                'PLANO PRINCIPAL',
                style: AppTypography.monoStyle(
                  size: 9,
                  letterSpacing: 1.5,
                  color: AppColors.lamp,
                ),
              ),
            ),
          Text(name, style: AppTypography.displayStyle(size: 20)),
          const SizedBox(height: Insets.md),
          Text(price, style: AppTypography.displayStyle(size: 27, color: AppColors.emulsion)),
          const SizedBox(height: 3),
          Text(period, style: AppTypography.bodyStyle(size: 11, color: AppColors.screenDim)),
          const SizedBox(height: Insets.sm),
          Text(description, style: AppTypography.bodyStyle(size: 13, color: AppColors.screen)),
          const SizedBox(height: Insets.md),
          const Divider(color: AppColors.ash),
          const SizedBox(height: Insets.sm),
          for (final feature in features)
            Padding(
              padding: const EdgeInsets.only(bottom: Insets.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.check_rounded, size: 17, color: AppColors.lamp),
                  const SizedBox(width: Insets.xs),
                  Expanded(
                    child: Text(
                      feature,
                      style: AppTypography.bodyStyle(size: 12, color: AppColors.screen),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: Insets.md),
          SizedBox(
            width: double.infinity,
            child: featured
                ? FilledButton(onPressed: onPressed, child: Text(action))
                : OutlinedButton(onPressed: onPressed, child: Text(action)),
          ),
        ],
      ),
    );
  }
}
