import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/data/repositories/viewer_access_repository.dart';
import 'package:telaviva/features/settings/view/settings_sheet.dart';
import 'package:go_router/go_router.dart';

class ViewerAccountPage extends StatefulWidget {
  const ViewerAccountPage({super.key});
  @override
  State<ViewerAccountPage> createState() => _ViewerAccountPageState();
}

class _ViewerAccountPageState extends State<ViewerAccountPage> {
  final _name = TextEditingController();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _otp = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _name.dispose();
    _identifier.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _submit(ViewerAccessRepository access) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (_password.text.trim().length < 8) {
        throw ArgumentError('A senha precisa ter pelo menos 8 caracteres.');
      }
      if (access.passwordRecoveryPending && _password.text != _confirmPassword.text) {
        throw ArgumentError('As senhas não coincidem. Confira os dois campos.');
      }
      if (access.passwordRecoveryPending) {
        await access.updatePassword(password: _password.text);
      } else if (_register) {
        if (_name.text.trim().isEmpty) {
          throw ArgumentError('Informe seu nome para criar a conta.');
        }
        if (_identifier.text.trim().isEmpty) {
          throw ArgumentError('Informe seu e-mail ou telefone.');
        }
        await access.signUp(name: _name.text, identifier: _identifier.text, password: _password.text);
      } else {
        if (_identifier.text.trim().isEmpty) {
          throw ArgumentError('Informe seu e-mail ou telefone.');
        }
        await access.signIn(identifier: _identifier.text, password: _password.text);
      }
      if (mounted && access.message != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(access.message!)));
      }
    } on Object catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(access.message ?? error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyPhone(ViewerAccessRepository access) async {
    setState(() => _busy = true);
    try {
      await access.verifyPhoneOtp(_otp.text);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(access.message ?? 'Telefone confirmado.')),
      );
    } on Object catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(access.message ?? error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resendEmailConfirmation(ViewerAccessRepository access) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await access.resendEmailConfirmation(
        email: access.pendingEmail ?? _identifier.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(access.message ?? 'Confira seu Gmail.')),
        );
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(access.message ?? error.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestPasswordReset(ViewerAccessRepository access) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await access.requestPasswordReset(identifier: _identifier.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(access.message ?? 'Verifique seu e-mail.')),
        );
      }
    } on Object catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(access.message ?? error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }


  @override
  Widget build(BuildContext context) {
    final access = context.read<ViewerAccessRepository>();
    if (_identifier.text.isEmpty && access.rememberedIdentifier.isNotEmpty) {
      _identifier.text = access.rememberedIdentifier;
    }
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.emulsion,
        title: Text('Minha conta', style: AppTypography.displayStyle(size: 19)),
        actions: [IconButton(tooltip: 'Voltar ao início', onPressed: () => context.go('/'), icon: const Icon(Icons.home_rounded))],
      ),
      body: AnimatedBuilder(
        animation: access,
        builder: (context, _) {
          if (access.loading) return const Center(child: CircularProgressIndicator());
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Insets.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.soot,
                    border: Border.all(color: AppColors.ash),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(Insets.lg),
                    child: access.passwordRecoveryPending
                        ? _authContent(access)
                        : (access.authenticated ? _accountContent(access) : _authContent(access)),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _authContent(ViewerAccessRepository access) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('TELAVIVA', style: AppTypography.monoStyle(size: 12, letterSpacing: 3, color: AppColors.lamp)),
        const SizedBox(height: Insets.md),
        Text(
          access.pendingEmailConfirmation
              ? 'Confirme seu e-mail'
              : (access.passwordRecoveryPending
                  ? 'Defina uma nova senha'
                  : (_register ? 'Crie sua conta' : 'Entre para assistir')),
          style: AppTypography.displayStyle(size: 27),
        ),
        const SizedBox(height: Insets.xs),
        Text(
          access.pendingEmailConfirmation
              ? 'Só falta uma confirmação rápida para ativar seu acesso ao TelaViva.'
              : (access.passwordRecoveryPending
                  ? 'Escolha uma senha nova com pelo menos 8 caracteres.'
                  : (_register
                      ? 'Cada conta recebe 7 dias de acesso grátis, sem cartão.'
                      : 'Entre com seu e-mail ou telefone e continue de onde parou.')),
          style: AppTypography.bodyStyle(size: 14, color: AppColors.screenDim),
        ),
        const SizedBox(height: Insets.lg),
        if (access.pendingEmailConfirmation) ...[
          Container(
            padding: const EdgeInsets.all(Insets.md),
            decoration: BoxDecoration(
              color: AppColors.ink,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.lamp.withValues(alpha: 0.55)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.mark_email_unread_outlined, color: AppColors.lamp, size: 38),
                const SizedBox(height: Insets.sm),
                Text(
                  'Falta só confirmar seu e-mail',
                  textAlign: TextAlign.center,
                  style: AppTypography.displayStyle(size: 20),
                ),
                const SizedBox(height: Insets.xs),
                Text(
                  'Enviamos um link para ${access.pendingEmail ?? _identifier.text}. Abra o Gmail e toque em “Confirmar meu e-mail” para liberar sua conta.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyStyle(size: 13, color: AppColors.screenDim),
                ),
                const SizedBox(height: Insets.md),
                FilledButton.icon(
                  onPressed: _busy ? null : () => _resendEmailConfirmation(access),
                  icon: const Icon(Icons.forward_to_inbox_rounded),
                  label: const Text('Reenviar confirmação'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.lamp,
                    foregroundColor: AppColors.ink,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
                const SizedBox(height: Insets.xs),
                TextButton(
                  onPressed: _busy ? null : () async {
                    await access.clearPendingEmailConfirmation();
                    if (mounted) setState(() => _register = false);
                  },
                  child: const Text('Voltar para entrar na conta'),
                ),
                Text(
                  'Se não aparecer, confira Spam, Promoções e Todas as mensagens.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyStyle(size: 11, color: AppColors.screenDim),
                ),
              ],
            ),
          ),
        ] else ...[
          if (_register && !access.passwordRecoveryPending) ...[
            _field(_name, 'Seu nome', textInputAction: TextInputAction.next),
            const SizedBox(height: Insets.sm),
          ],
          if (!access.passwordRecoveryPending) ...[
            _field(
              _identifier,
              'E-mail ou telefone com código do país',
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: Insets.sm),
          ],
          TextField(
            controller: _password,
            obscureText: _obscure,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(access),
            decoration: _decoration(access.passwordRecoveryPending ? 'Nova senha' : 'Senha').copyWith(
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
              ),
            ),
          ),
          if (access.passwordRecoveryPending) ...[
            const SizedBox(height: Insets.sm),
            TextField(
              controller: _confirmPassword,
              obscureText: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(access),
              decoration: _decoration('Confirmar nova senha'),
            ),
          ],
          if (!_register && access.rememberedIdentifier.isNotEmpty) ...[
            const SizedBox(height: Insets.xs),
            Row(
              children: [
                const Icon(Icons.bookmark_added_outlined, size: 15, color: AppColors.lamp),
                const SizedBox(width: Insets.xs),
                Expanded(
                  child: Text(
                    'Conta lembrada neste dispositivo. Sua senha não fica salva.',
                    style: AppTypography.bodyStyle(size: 11, color: AppColors.screenDim),
                  ),
                ),
                TextButton(
                  onPressed: _busy ? null : () async {
                    await access.clearRememberedIdentifier();
                    _identifier.clear();
                    if (mounted) setState(() {});
                  },
                  child: const Text('Limpar'),
                ),
              ],
            ),
          ],
          if (access.pendingPhone) ...[
            const SizedBox(height: Insets.md),
            Text(
              'Digite o código enviado por SMS para confirmar seu telefone.',
              style: AppTypography.bodyStyle(size: 13, color: AppColors.screenDim),
            ),
            const SizedBox(height: Insets.sm),
            _field(_otp, 'Código SMS', keyboardType: TextInputType.number, textInputAction: TextInputAction.done),
            const SizedBox(height: Insets.sm),
            OutlinedButton(
              onPressed: _busy ? null : () => _verifyPhone(access),
              child: const Text('Confirmar telefone'),
            ),
          ],
          const SizedBox(height: Insets.lg),
          FilledButton(
            onPressed: _busy ? null : () => _submit(access),
            style: FilledButton.styleFrom(backgroundColor: AppColors.lamp, foregroundColor: AppColors.ink, padding: const EdgeInsets.symmetric(vertical: 15)),
            child: _busy
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(
                    access.passwordRecoveryPending
                        ? 'Salvar nova senha'
                        : (_register ? 'Criar conta e iniciar teste grátis' : 'Entrar'),
                  ),
          ),
          if (!access.passwordRecoveryPending && !_register) ...[
            const SizedBox(height: Insets.xs),
            TextButton(
              onPressed: _busy ? null : () => _requestPasswordReset(access),
              child: const Text('Esqueci minha senha'),
            ),
          ],
          if (!access.passwordRecoveryPending) ...[
            const SizedBox(height: Insets.md),
            TextButton(
              onPressed: _busy ? null : () => setState(() => _register = !_register),
              child: Text(
                _register ? 'Já tenho conta · Entrar' : 'Ainda não tenho conta · Criar conta',
                style: const TextStyle(color: AppColors.screen),
              ),
            ),
          ],
        ],
        const SizedBox(height: Insets.sm),
        Text(
          'O acesso é individual. Compartilhar o link do TelaViva não transfere o período VIP.',
          textAlign: TextAlign.center,
          style: AppTypography.bodyStyle(size: 11, color: AppColors.screenDim),
        ),
      ],
    );
  }

  Widget _accountContent(ViewerAccessRepository access) {
    final expiry = access.expiryDate;
    final expiryText = expiry == null ? 'Não disponível' : DateFormat('dd/MM/yyyy HH:mm').format(expiry.toLocal());
    final status = access.active ? (access.isTrial ? 'Teste grátis ativo' : 'VIP ativo') : 'Acesso expirado';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('SUA CONTA', style: AppTypography.monoStyle(size: 11, letterSpacing: 2.5, color: AppColors.lamp)),
        const SizedBox(height: Insets.md),
        Text(access.displayName.isEmpty ? 'Bem-vindo ao TelaViva' : access.displayName, style: AppTypography.displayStyle(size: 25)),
        const SizedBox(height: Insets.xs),
        Text(access.email ?? access.phone ?? '', style: AppTypography.bodyStyle(size: 13, color: AppColors.screenDim)),
        const SizedBox(height: Insets.sm),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: Insets.md, vertical: Insets.sm),
          decoration: BoxDecoration(
            color: AppColors.ink,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.ash),
          ),
          child: Row(
            children: [
              const Icon(Icons.fingerprint_rounded, color: AppColors.lamp, size: 19),
              const SizedBox(width: Insets.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ID DO USUÁRIO', style: AppTypography.monoStyle(size: 9, letterSpacing: 1.5, color: AppColors.screenDim)),
                    const SizedBox(height: 3),
                    SelectableText(
                      access.userId ?? 'ID indisponível',
                      style: AppTypography.monoStyle(size: 11, color: AppColors.emulsion),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Copiar ID',
                onPressed: access.userId == null ? null : () {
                  Clipboard.setData(ClipboardData(text: access.userId!));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('ID copiado.')),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => openSettingsSheet(context),
            icon: const Icon(Icons.tune_rounded, size: 17),
            label: const Text('Configurações do aplicativo'),
          ),
        ),
        const SizedBox(height: Insets.lg),
        Container(
          padding: const EdgeInsets.all(Insets.md),
          decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.ash)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(status, style: AppTypography.displayStyle(size: 18, color: access.active ? AppColors.lamp : AppColors.screen)),
              const SizedBox(height: Insets.xs),
              Text(access.active ? '${access.daysRemaining} dia(s) restante(s)' : 'Seu período de acesso terminou.', style: AppTypography.bodyStyle(size: 14, color: AppColors.screenDim)),
              const SizedBox(height: Insets.xs),
              Text('Validade: $expiryText', style: AppTypography.monoStyle(size: 11, color: AppColors.screenDim)),
            ],
          ),
        ),
        const SizedBox(height: Insets.md),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.push('/area-reservada'),
            icon: const Icon(Icons.lock_outline_rounded, size: 17),
            label: const Text('Área reservada'),
          ),
        ),
        const SizedBox(height: Insets.lg),
        if (access.active)
          OutlinedButton.icon(onPressed: access.refreshViewer, icon: const Icon(Icons.refresh_rounded), label: const Text('Atualizar validade')),
        if (access.isAdmin) ...[
          const SizedBox(height: Insets.md),
          OutlinedButton.icon(onPressed: () => context.push('/admin/vip'), icon: const Icon(Icons.admin_panel_settings_outlined), label: const Text('Administração VIP')),
        ],
        const SizedBox(height: Insets.md),
        TextButton(
          onPressed: () async { await access.signOut(); if (mounted) setState(() {}); },
          child: const Text('Sair da conta'),
        ),
      ],
    );
  }

  Widget _field(TextEditingController controller, String label, {TextInputType? keyboardType, TextInputAction? textInputAction}) => TextField(
    controller: controller,
    keyboardType: keyboardType,
    textInputAction: textInputAction,
    decoration: _decoration(label),
  );

  InputDecoration _decoration(String label) => InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(color: AppColors.screenDim),
    filled: true,
    fillColor: AppColors.ink,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: AppColors.ash)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: AppColors.ash)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: AppColors.lamp)),
  );
}
