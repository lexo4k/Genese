import 'dart:convert';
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
import 'package:url_launcher/url_launcher.dart';

class ViewerAccountPage extends StatefulWidget {
  const ViewerAccountPage({super.key});
  @override
  State<ViewerAccountPage> createState() => _ViewerAccountPageState();
}

class _ViewerAccountPageState extends State<ViewerAccountPage> {
  final _name = TextEditingController();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _passwordConfirm = TextEditingController();
  String? _accountNotice;
  final _otp = TextEditingController();
  final _contactEmail = TextEditingController();
  final _contactPhone = TextEditingController();
  final _contactOtp = TextEditingController();
  final _cpf = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _obscure = true;
  Future<List<Map<String, dynamic>>>? _deviceSlotsFuture;

  @override
  void dispose() {
    _name.dispose();
    _identifier.dispose();
    _password.dispose();
    _passwordConfirm.dispose();
    _otp.dispose();
    _contactEmail.dispose();
    _contactPhone.dispose();
    _contactOtp.dispose();
    _cpf.dispose();
    super.dispose();
  }

  Future<void> _submit(ViewerAccessRepository access) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (_password.text.length < 8) {
        throw ArgumentError('A senha precisa ter pelo menos 8 caracteres.');
      }
      if ((_register || access.passwordRecoveryPending) &&
          _password.text != _passwordConfirm.text) {
        throw ArgumentError('As duas senhas não conferem. Digite novamente.');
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
        if (access.message!.contains('já possui uma conta')) {
          setState(() {
            _register = false;
            _accountNotice = 'Este e-mail já está cadastrado no TelaViva. Entre com a senha que você já criou ou toque em “Esqueci minha senha” para definir outra.';
          });
        }
        if (access.passwordRecoveryPending == false) _passwordConfirm.clear();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(access.message!)));
      }
    } on Object catch (error) {
      if (mounted && (access.message ?? '').toLowerCase().contains('já existe')) {
        setState(() {
          _register = false;
          _accountNotice = 'Esta conta já existe. Você não precisa criar outra: entre ou recupere sua senha.';
        });
      }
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

  Future<void> _claimFreeTrial(ViewerAccessRepository access) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await access.claimFreeTrial(cpf: _cpf.text);
      _cpf.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(access.message ?? 'Teste grátis ativado.')),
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

  Future<void> _changeContact(ViewerAccessRepository access, {required bool phone}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (phone) { await access.addPhoneToAccount(phone: _contactPhone.text); }
      else { await access.addEmailToAccount(email: _contactEmail.text); }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(access.message ?? 'Solicitação enviada.')));
    } on Object catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(access.message ?? error.toString())));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _verifyContact(ViewerAccessRepository access, {required bool phone}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await access.verifyContactOtp(_contactOtp.text, phone: phone);
      _contactOtp.clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(access.message ?? 'Contato confirmado.')));
    } on Object catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(access.message ?? error.toString())));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _verifyPhoneRecovery(ViewerAccessRepository access) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await access.verifyPhoneRecoveryOtp(_otp.text);
      _password.clear();
      _passwordConfirm.clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(access.message ?? 'Código confirmado.')));
    } on Object catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(access.message ?? error.toString())));
    } finally { if (mounted) setState(() => _busy = false); }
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
                      ? 'Cada conta recebe 7 dias grátis, sem cartão. Depois, R\$ 19,40 por 30 dias, em pagamento único. Não há renovação automática.'
                      : 'Entre com seu e-mail ou telefone e continue de onde parou.')),
          style: AppTypography.bodyStyle(size: 14, color: AppColors.screenDim),
        ),
        const SizedBox(height: Insets.lg),
        if (_accountNotice != null && !access.passwordRecoveryPending) ...[
          Container(
            margin: const EdgeInsets.only(bottom: Insets.md),
            padding: const EdgeInsets.all(Insets.md),
            decoration: BoxDecoration(
              color: AppColors.lamp.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.lamp.withValues(alpha: 0.65)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline_rounded, color: AppColors.lamp),
                const SizedBox(width: Insets.sm),
                Expanded(
                  child: Text(
                    _accountNotice!,
                    style: AppTypography.bodyStyle(size: 13, color: AppColors.emulsion),
                  ),
                ),
              ],
            ),
          ),
        ],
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
                  child: const Text('Já confirmei meu e-mail · Entrar agora'),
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
          if (access.pendingPhoneRecovery) ...[
            Text('Digite o código SMS para continuar a recuperação.', style: AppTypography.bodyStyle(size: 13, color: AppColors.screenDim)),
            const SizedBox(height: Insets.sm),
            _field(_otp, 'Código SMS', keyboardType: TextInputType.number),
            OutlinedButton(onPressed: _busy ? null : () => _verifyPhoneRecovery(access), child: const Text('Confirmar código SMS')),
          ],
          if (!access.pendingPhoneRecovery || access.passwordRecoveryPending)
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
          if (_register || access.passwordRecoveryPending) ...[
            const SizedBox(height: Insets.sm),
            TextField(
              controller: _passwordConfirm,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(access),
              decoration: _decoration(access.passwordRecoveryPending ? 'Confirme a nova senha' : 'Confirme sua senha'),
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
              onPressed: _busy ? null : () => setState(() { _register = !_register; _accountNotice = null; _password.clear(); _passwordConfirm.clear(); }),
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


  Future<void> _openBilling(ViewerAccessRepository access) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final url = access.active && access.hasSubscription
          ? await access.createCustomerPortalSession()
          : await access.createCheckoutSession();
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) throw StateError('Não foi possível abrir a página segura do Mercado Pago.');
    } on Object catch (error) {
      if (mounted) {
        final message = error.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPixBilling(ViewerAccessRepository access) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final checkout = await access.createPixCheckout();
      if (!mounted) return;
      final pix = Map<String, dynamic>.from(checkout['pix'] as Map);
      final copyPaste = pix['copy_paste'] as String;
      final imageData = pix['qr_code_image'] as String;
      final comma = imageData.indexOf(',');
      if (comma < 0) throw StateError('A imagem do QR Code retornou em formato inválido.');
      final qrBytes = base64Decode(imageData.substring(comma + 1));
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: AppColors.soot,
          title: Text('Pix · TelaViva Play', style: AppTypography.displayStyle(size: 21)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('R\$ 19,40 · 30 dias de acesso', style: AppTypography.bodyStyle(size: 14, color: AppColors.lamp)),
                const SizedBox(height: Insets.xs),
                Text('Pagamento único para o TelaViva Play.', textAlign: TextAlign.center, style: AppTypography.bodyStyle(size: 12, color: AppColors.emulsion)),
                const SizedBox(height: Insets.xs),
                Text('CNPJ da chave Pix: 70.658.080/0001-52', textAlign: TextAlign.center, style: AppTypography.bodyStyle(size: 12, color: AppColors.emulsion)),
                const SizedBox(height: Insets.xs),
                Text('Ao abrir seu banco, o nome do recebedor pode aparecer conforme o cadastro oficial da conta Efí.', textAlign: TextAlign.center, style: AppTypography.bodyStyle(size: 11, color: AppColors.screenDim)),
                const SizedBox(height: Insets.md),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                  child: Image.memory(qrBytes, width: 230, height: 230, fit: BoxFit.contain),
                ),
                const SizedBox(height: Insets.md),
                Text('Abra o aplicativo do seu banco e escaneie o QR Code. Ou copie o código Pix abaixo.', style: AppTypography.bodyStyle(size: 12, color: AppColors.screenDim)),
                const SizedBox(height: Insets.sm),
                SelectableText(copyPaste, maxLines: 4, style: AppTypography.monoStyle(size: 10, color: AppColors.emulsion)),
                const SizedBox(height: Insets.sm),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: copyPaste));
                      if (dialogContext.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Código Pix copiado.')));
                      }
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copiar código Pix'),
                    style: FilledButton.styleFrom(backgroundColor: AppColors.lamp, foregroundColor: AppColors.ink),
                  ),
                ),
                Text('Após pagar, toque em “Já paguei” para atualizar o acesso VIP.', textAlign: TextAlign.center, style: AppTypography.bodyStyle(size: 11, color: AppColors.screenDim)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Fechar')),
            FilledButton(
              onPressed: () async {
                try {
                  final confirmed = await access.refreshPixPaymentStatus();
                  if (!dialogContext.mounted) return;
                  if (confirmed) {
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pix confirmado pela Efí. Seu VIP está ativo.')));
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A Efí ainda não confirmou este Pix. Aguarde alguns instantes e consulte novamente.')));
                  }
                } on Object catch (error) {
                  if (dialogContext.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Não foi possível consultar a Efí: $error')));
                }
              },
              child: const Text('Já paguei · Consultar Efí'),
            ),
          ],
        ),
      );
    } on Object catch (error) {
      if (mounted) {
        final message = error.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }


  Future<void> _releaseDevice(ViewerAccessRepository access, int slot, {required bool current}) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.soot,
        title: const Text('Desconectar aparelho?'),
        content: Text(
          current
              ? 'Este aparelho será removido e sua conta será desconectada aqui.'
              : 'O aparelho será removido da conta e desconectado automaticamente em até 30 segundos.',
          style: AppTypography.bodyStyle(size: 13, color: AppColors.screenDim),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.lamp, foregroundColor: AppColors.ink),
            child: const Text('Desconectar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await access.releaseDeviceSlot(slot);
      if (current) {
        await access.signOutLocally();
      } else {
        _deviceSlotsFuture = access.loadDeviceSlots();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(current ? 'Aparelho liberado e conta desconectada.' : 'Aparelho liberado. A sessão dele será encerrada em até 30 segundos.')),
        );
      }
    } on Object catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _deviceSlotTile(ViewerAccessRepository access, int slot, List<Map<String, dynamic>> devices) {
    final matches = devices.where((item) => item['slot'] == slot).toList();
    final device = matches.isEmpty ? null : matches.first;
    final isCurrent = device != null && device['device_id'] == access.currentDeviceId;
    final label = switch (slot) {
      1 => 'Quarto 1',
      2 => 'Quarto 2',
      _ => 'Sala de estar',
    };
    final deviceName = device?['device_name'] as String? ?? 'Aparelho';
    final platform = device?['platform'] as String? ?? '';
    final model = device?['device_model'] as String? ?? '';
    final room = device?['room_name'] as String? ?? label;
    final lastSeen = device?['last_seen_at'] is String
        ? DateTime.tryParse(device!['last_seen_at'] as String)
        : null;
    final lastSeenText = lastSeen == null
        ? 'Atividade ainda não registrada'
        : 'Visto por último: ${DateFormat('dd/MM/yyyy HH:mm').format(lastSeen.toLocal())}';
    return Container(
      margin: const EdgeInsets.only(top: Insets.xs),
      padding: const EdgeInsets.symmetric(horizontal: Insets.md, vertical: Insets.sm),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isCurrent ? AppColors.lamp : AppColors.ash),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              platform == 'Android TV' ? Icons.tv_rounded : Icons.devices_rounded,
              color: device == null ? AppColors.screenDim : AppColors.lamp,
              size: 21,
            ),
          ),
          const SizedBox(width: Insets.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTypography.bodyStyle(size: 13, color: AppColors.emulsion)),
                Text(
                  device == null ? 'Disponível' : '$deviceName · $platform',
                  style: AppTypography.bodyStyle(size: 12, color: device == null ? AppColors.screenDim : AppColors.lamp),
                ),
                if (device != null && model.isNotEmpty && model != deviceName)
                  Text(model, style: AppTypography.bodyStyle(size: 11, color: AppColors.screenDim)),
                if (device != null)
                  Text('Local: $room', style: AppTypography.bodyStyle(size: 11, color: AppColors.screenDim)),
                if (device != null)
                  Text(lastSeenText, style: AppTypography.bodyStyle(size: 10, color: AppColors.screenDim)),
                if (isCurrent)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('APARELHO ATUAL', style: AppTypography.monoStyle(size: 9, letterSpacing: 1.1, color: AppColors.lamp)),
                  ),
              ],
            ),
          ),
          if (device != null)
            TextButton(
              onPressed: _busy ? null : () => _releaseDevice(access, slot, current: isCurrent),
              child: const Text('Desconectar'),
            ),
        ],
      ),
    );
  }

  Widget _deviceSlotsSection(ViewerAccessRepository access) {
    _deviceSlotsFuture ??= access.loadDeviceSlots();
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _deviceSlotsFuture,
      builder: (context, snapshot) {
        final devices = snapshot.data ?? const <Map<String, dynamic>>[];
        return Container(
          margin: const EdgeInsets.only(top: Insets.md),
          padding: const EdgeInsets.all(Insets.md),
          decoration: BoxDecoration(
            color: AppColors.soot,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.ash),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('APARELHOS AUTORIZADOS', style: AppTypography.monoStyle(size: 10, letterSpacing: 1.8, color: AppColors.lamp)),
              const SizedBox(height: Insets.xs),
              Text('Sua conta pode usar três aparelhos no total, incluindo este. Veja o modelo, o cômodo e a última atividade de cada um.', style: AppTypography.bodyStyle(size: 12, color: AppColors.screenDim)),
              if (snapshot.connectionState == ConnectionState.waiting) ...[
                const SizedBox(height: Insets.md),
                const Center(child: CircularProgressIndicator()),
              ] else if (snapshot.hasError) ...[
                const SizedBox(height: Insets.sm),
                Text('Não foi possível carregar os aparelhos.', style: AppTypography.bodyStyle(size: 12, color: AppColors.screenDim)),
                TextButton(
                  onPressed: () => setState(() => _deviceSlotsFuture = access.loadDeviceSlots()),
                  child: const Text('Tentar novamente'),
                ),
              ] else ...[
                _deviceSlotTile(access, 1, devices),
                _deviceSlotTile(access, 2, devices),
                _deviceSlotTile(access, 3, devices),
              ],
              if (access.deviceLimitReached) ...[
                const SizedBox(height: Insets.sm),
                Text('Os três aparelhos já estão ocupados. Libere um aparelho antigo para autorizar este.', style: AppTypography.bodyStyle(size: 12, color: AppColors.lamp)),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _accountContent(ViewerAccessRepository access) {
    final expiry = access.expiryDate;
    final expiryText = expiry == null ? 'Não disponível' : DateFormat('dd/MM/yyyy HH:mm').format(expiry.toLocal());
    final status = access.active
        ? (access.isManualGrant
            ? 'Acesso VIP liberado pela equipe TelaViva'
            : (access.isTrial ? 'Teste grátis ativo' : 'VIP pago ativo'))
        : 'Acesso expirado';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('SUA CONTA', style: AppTypography.monoStyle(size: 11, letterSpacing: 2.5, color: AppColors.lamp)),
        const SizedBox(height: Insets.md),
        Text(access.displayName.isEmpty ? 'Bem-vindo ao TelaViva' : access.displayName, style: AppTypography.displayStyle(size: 25)),
        const SizedBox(height: Insets.xs),
        Text(access.email ?? access.phone ?? '', style: AppTypography.bodyStyle(size: 13, color: AppColors.screenDim)),
        const SizedBox(height: Insets.md),
        Text('CONTATOS DA CONTA', style: AppTypography.monoStyle(size: 10, letterSpacing: 1.8, color: AppColors.lamp)),
        const SizedBox(height: Insets.xs),
        Text('Os contatos já vinculados aparecem aqui. Só solicite um novo contato quando ele ainda não estiver cadastrado.', style: AppTypography.bodyStyle(size: 12, color: AppColors.screenDim)),
        if (access.email == null || access.email!.trim().isEmpty) ...[
          const SizedBox(height: Insets.sm),
          _field(_contactEmail, 'Adicionar e-mail', keyboardType: TextInputType.emailAddress),
          const SizedBox(height: Insets.xs),
          OutlinedButton(onPressed: _busy ? null : () => _changeContact(access, phone: false), child: const Text('Adicionar e confirmar e-mail')),
        ] else ...[
          const SizedBox(height: Insets.sm),
          Row(children: [
            const Icon(Icons.mark_email_read_outlined, color: AppColors.lamp, size: 18),
            const SizedBox(width: Insets.xs),
            Expanded(child: Text('E-mail já vinculado: ${access.email}', style: AppTypography.bodyStyle(size: 12, color: AppColors.emulsion))),
          ]),
        ],
        if (access.phone == null || access.phone!.trim().isEmpty) ...[
          const SizedBox(height: Insets.sm),
          _field(_contactPhone, 'Adicionar telefone com +55...', keyboardType: TextInputType.phone),
          const SizedBox(height: Insets.xs),
          OutlinedButton(onPressed: _busy ? null : () => _changeContact(access, phone: true), child: const Text('Adicionar e confirmar telefone')),
        ] else ...[
          const SizedBox(height: Insets.sm),
          Row(children: [
            const Icon(Icons.phone_iphone_rounded, color: AppColors.lamp, size: 18),
            const SizedBox(width: Insets.xs),
            Expanded(child: Text('Telefone já vinculado: ${access.phone}', style: AppTypography.bodyStyle(size: 12, color: AppColors.emulsion))),
          ]),
        ],
        if (access.pendingContactEmail || access.pendingContactPhone) ...[
          const SizedBox(height: Insets.sm),
          _field(_contactOtp, 'Código de confirmação', keyboardType: TextInputType.number),
          if (access.pendingContactEmail) OutlinedButton(onPressed: _busy ? null : () => _verifyContact(access, phone: false), child: const Text('Confirmar e-mail')),
          if (access.pendingContactPhone) OutlinedButton(onPressed: _busy ? null : () => _verifyContact(access, phone: true), child: const Text('Confirmar telefone')),
        ],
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
        if (!access.active) ...[
          Container(
            margin: const EdgeInsets.only(top: Insets.md),
            padding: const EdgeInsets.all(Insets.md),
            decoration: BoxDecoration(
              color: AppColors.ink,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.lamp.withValues(alpha: 0.55)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('TESTE GRÁTIS · 7 DIAS', style: AppTypography.monoStyle(size: 10, letterSpacing: 1.8, color: AppColors.lamp)),
                const SizedBox(height: Insets.xs),
                Text('Para liberar o teste, confirme um telefone por SMS e informe um CPF válido. Cada CPF e telefone podem receber o benefício uma única vez.', style: AppTypography.bodyStyle(size: 12, color: AppColors.screenDim)),
                const SizedBox(height: Insets.sm),
                _field(_cpf, 'CPF (somente números)', keyboardType: TextInputType.number),
                const SizedBox(height: Insets.sm),
                FilledButton(
                  onPressed: _busy ? null : () => _claimFreeTrial(access),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.lamp, foregroundColor: AppColors.ink),
                  child: const Text('Validar e ativar 7 dias grátis'),
                ),
                Text('Se não quiser usar o teste grátis, você pode pagar diretamente por 30 dias de VIP.', textAlign: TextAlign.center, style: AppTypography.bodyStyle(size: 10, color: AppColors.screenDim)),
              ],
            ),
          ),
        ],
        _deviceSlotsSection(access),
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
              Text(
                access.active
                    ? (access.isManualGrant
                        ? 'Cortesia ativa · ${access.daysRemaining} dia(s) restante(s)'
                        : '${access.daysRemaining} dia(s) restante(s)')
                    : 'Seu período de acesso terminou.',
                style: AppTypography.bodyStyle(size: 14, color: AppColors.screenDim),
              ),
              const SizedBox(height: Insets.xs),
              Text('Validade: $expiryText', style: AppTypography.monoStyle(size: 11, color: AppColors.screenDim)),
            ],
          ),
        ),
        const SizedBox(height: Insets.md),
        if (!access.active) ...[
          Container(
            padding: const EdgeInsets.all(Insets.md),
            decoration: BoxDecoration(
              color: AppColors.soot,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.ash),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('TELAVIVA VIP', style: AppTypography.monoStyle(
                  size: 10, letterSpacing: 2, color: AppColors.lamp,
                )),
                const SizedBox(height: Insets.xs),
                Text('R\$ 19,40', style: AppTypography.displayStyle(
                  size: 28, color: AppColors.silver,
                )),
                Text('30 dias de acesso VIP', style: AppTypography.bodyStyle(
                  size: 12, color: AppColors.screenDim,
                )),
                const SizedBox(height: Insets.xs),
                Text(
                  'Pagamento único de R\$ 19,40 por 30 dias. Não é assinatura e não há renovação automática. Para estender o acesso, faça um novo pagamento.',
                  style: AppTypography.bodyStyle(size: 11, color: AppColors.screenDim),
                ),
                const SizedBox(height: Insets.md),
                FilledButton.icon(
                  onPressed: _busy ? null : () => _openBilling(access),
                  icon: const Icon(Icons.credit_card_rounded),
                  label: const Text('Pagar com cartão · 30 dias'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.lamp,
                    foregroundColor: AppColors.emulsion,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
                const SizedBox(height: Insets.xs),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _openPixBilling(access),
                  icon: const Icon(Icons.qr_code_2_rounded),
                  label: const Text('Pagar com Pix · 30 dias'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.silver,
                    side: const BorderSide(color: AppColors.silver),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
                const SizedBox(height: Insets.xs),
                Text(
                  'O Pix é um pagamento único. A renovação exige um novo pagamento.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyStyle(size: 10, color: AppColors.screenDim),
                ),
              ],
            ),
          ),
        ] else if (access.active && access.hasSubscription)
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _openBilling(access),
            icon: const Icon(Icons.manage_accounts_rounded),
            label: const Text('Gerenciar assinatura'),
          )
        else
          Container(
            padding: const EdgeInsets.all(Insets.md),
            decoration: BoxDecoration(
              color: AppColors.ink,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.lamp.withValues(alpha: 0.45)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.verified_rounded, color: AppColors.lamp),
                const SizedBox(width: Insets.sm),
                Expanded(
                  child: Text(
                    access.isTrial
                        ? 'Seu teste grátis está ativo. Você não precisa gerar uma cobrança enquanto este acesso estiver válido.'
                        : 'Seu acesso VIP está ativo e vinculado a esta conta. Nenhuma nova cobrança será gerada enquanto a validade estiver vigente.',
                    style: AppTypography.bodyStyle(size: 12, color: AppColors.emulsion),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: Insets.md),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.push('/area-reservada'),
            icon: const Icon(Icons.lock_outline_rounded, size: 17),
            label: const Text('Área +18 · protegida por código'),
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
        OutlinedButton.icon(
          onPressed: _busy ? null : () async {
            setState(() {
              _register = true;
              _accountNotice = null;
              _password.clear();
              _passwordConfirm.clear();
            });
            await access.signOut();
          },
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('Sair e criar outra conta'),
        ),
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
