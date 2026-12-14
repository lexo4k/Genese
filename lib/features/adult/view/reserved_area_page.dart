import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/data/repositories/viewer_access_repository.dart';

/// Private adult-area entry point. No adult metadata, artwork, search results,
/// or playback is rendered until a compliant age-verification provider is
/// integrated and returns a server-verified adult attestation.
class ReservedAreaPage extends StatelessWidget {
  const ReservedAreaPage({super.key});

  @override
  Widget build(BuildContext context) {
    final access = context.read<ViewerAccessRepository>();
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.emulsion,
        title: Text('Área reservada', style: AppTypography.displayStyle(size: 19)),
      ),
      body: AnimatedBuilder(
        animation: access,
        builder: (context, _) {
          if (access.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          final signedIn = access.authenticated;
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Insets.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Container(
                  padding: const EdgeInsets.all(Insets.xl),
                  decoration: BoxDecoration(
                    color: AppColors.soot,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AppColors.ash),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_rounded, size: 42, color: AppColors.lamp),
                      const SizedBox(height: Insets.md),
                      Text('TELAVIVA PRIVADO', style: AppTypography.monoStyle(size: 11, letterSpacing: 2.5, color: AppColors.lamp)),
                      const SizedBox(height: Insets.sm),
                      Text(
                        signedIn ? 'Acesso protegido' : 'Entre na sua conta',
                        textAlign: TextAlign.center,
                        style: AppTypography.displayStyle(size: 25),
                      ),
                      const SizedBox(height: Insets.sm),
                      Text(
                        signedIn
                            ? 'Esta área permanece bloqueada até a integração de um serviço confiável de verificação de idade. Nenhum título, imagem, prévia ou resultado adulto será exibido antes dessa validação.'
                            : 'A área reservada exige uma conta TelaViva e verificação confiável de idade antes de qualquer conteúdo ser exibido.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyStyle(size: 14, color: AppColors.screenDim),
                      ),
                      const SizedBox(height: Insets.lg),
                      if (!signedIn)
                        FilledButton(
                          onPressed: () => context.go('/account'),
                          style: FilledButton.styleFrom(backgroundColor: AppColors.lamp, foregroundColor: AppColors.ink),
                          child: const Text('Entrar na conta'),
                        )
                      else
                        const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.verified_user_outlined, size: 17, color: AppColors.screenDim),
                            SizedBox(width: Insets.xs),
                            Text('Verificação etária ainda não conectada', style: TextStyle(color: AppColors.screenDim, fontSize: 12)),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
