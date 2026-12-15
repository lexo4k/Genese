import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/data/repositories/viewer_access_repository.dart';

class ViewerPasswordResetPage extends StatefulWidget {
  const ViewerPasswordResetPage({super.key});

  @override
  State<ViewerPasswordResetPage> createState() =>
      _ViewerPasswordResetPageState();
}

class _ViewerPasswordResetPageState extends State<ViewerPasswordResetPage> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  bool _saved = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _save(ViewerAccessRepository access) async {
    if (_busy) return;
    final password = _password.text;
    if (password.length < 8) {
      setState(() => _error = 'A nova senha precisa ter pelo menos 8 caracteres.');
      return;
    }
    if (password != _confirmation.text) {
      setState(() => _error = 'As duas senhas não conferem. Digite novamente.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await access.updatePassword(password: password);
      if (mounted) setState(() => _saved = true);
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = access.message ??
            error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = context.read<ViewerAccessRepository>();
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.emulsion,
        title: Text('Redefinir senha',
            style: AppTypography.displayStyle(size: 19)),
        actions: [
          IconButton(
            tooltip: 'Voltar ao início',
            onPressed: () => context.go('/'),
            icon: const Icon(Icons.home_rounded),
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: access,
        builder: (context, _) {
          if (access.loading) {
            return const Center(child: CircularProgressIndicator());
          }
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Insets.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Container(
                  padding: const EdgeInsets.all(Insets.lg),
                  decoration: BoxDecoration(
                    color: AppColors.soot,
                    border: Border.all(color: AppColors.ash),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: _content(access),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _content(ViewerAccessRepository access) {
    if (_saved) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.check_circle_outline_rounded,
              color: AppColors.lamp, size: 54),
          const SizedBox(height: Insets.md),
          Text('Senha atualizada',
              textAlign: TextAlign.center,
              style: AppTypography.displayStyle(size: 26)),
          const SizedBox(height: Insets.sm),
          Text(
            'Sua nova senha foi salva. Agora você já pode entrar no TelaViva.',
            textAlign: TextAlign.center,
            style: AppTypography.bodyStyle(
                size: 14, color: AppColors.screenDim),
          ),
          const SizedBox(height: Insets.lg),
          FilledButton(
            onPressed: () => context.go('/account'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.lamp,
              foregroundColor: AppColors.ink,
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
            child: const Text('Ir para minha conta'),
          ),
        ],
      );
    }

    if (!access.passwordRecoveryPending) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.link_off_rounded,
              color: AppColors.lamp, size: 48),
          const SizedBox(height: Insets.md),
          Text('Link inválido ou expirado',
              textAlign: TextAlign.center,
              style: AppTypography.displayStyle(size: 24)),
          const SizedBox(height: Insets.sm),
          Text(
            access.message ??
                'Para criar uma nova senha, solicite outro link de recuperação na página da sua conta.',
            textAlign: TextAlign.center,
            style: AppTypography.bodyStyle(
                size: 14, color: AppColors.screenDim),
          ),
          const SizedBox(height: Insets.lg),
          FilledButton(
            onPressed: () => context.go('/account'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.lamp,
              foregroundColor: AppColors.ink,
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
            child: const Text('Voltar para entrar'),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('TELAVIVA',
            style: AppTypography.monoStyle(
                size: 12, letterSpacing: 3, color: AppColors.lamp)),
        const SizedBox(height: Insets.md),
        Text('Crie sua nova senha',
            style: AppTypography.displayStyle(size: 27)),
        const SizedBox(height: Insets.xs),
        Text(
          'Escolha uma senha com pelo menos 8 caracteres e confirme no segundo campo.',
          style: AppTypography.bodyStyle(
              size: 14, color: AppColors.screenDim),
        ),
        const SizedBox(height: Insets.lg),
        TextField(
          controller: _password,
          obscureText: _obscure,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Nova senha',
            suffixIcon: IconButton(
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(
                  _obscure ? Icons.visibility : Icons.visibility_off),
            ),
          ),
        ),
        const SizedBox(height: Insets.md),
        TextField(
          controller: _confirmation,
          obscureText: _obscure,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(access),
          decoration:
              const InputDecoration(labelText: 'Confirmar nova senha'),
        ),
        if (_error != null) ...[
          const SizedBox(height: Insets.md),
          Text(_error!,
              style: AppTypography.bodyStyle(
                  size: 13, color: AppColors.lamp)),
        ],
        const SizedBox(height: Insets.lg),
        FilledButton(
          onPressed: _busy ? null : () => _save(access),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.lamp,
            foregroundColor: AppColors.ink,
            padding: const EdgeInsets.symmetric(vertical: 15),
          ),
          child: _busy
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Salvar nova senha'),
        ),
      ],
    );
  }
}
