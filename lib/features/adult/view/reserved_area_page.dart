import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/data/repositories/viewer_access_repository.dart';
import 'package:telaviva/features/adult/view/adult_catalog_view.dart';

class ReservedAreaPage extends StatefulWidget {
  const ReservedAreaPage({super.key});

  @override
  State<ReservedAreaPage> createState() => _ReservedAreaPageState();
}

class _ReservedAreaPageState extends State<ReservedAreaPage> {
  final _pinController = TextEditingController();
  final _emailCodeController = TextEditingController();
  final _currentPinController = TextEditingController();
  final _newPinController = TextEditingController();
  bool _busy = false;
  bool _unlocked = false;
  bool _changingPin = false;
  bool _emailCodeSent = false;
  String? _error;

  @override
  void dispose() {
    _pinController.dispose();
    _emailCodeController.dispose();
    _currentPinController.dispose();
    _newPinController.dispose();
    super.dispose();
  }

  Future<void> _verify(ViewerAccessRepository access) async {
    if (_pinController.text.length != 4) {
      setState(() => _error = 'Digite os quatro números do código.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await access.verifyAdultPin(_pinController.text);
      if (mounted) setState(() { _unlocked = true; _pinController.clear(); });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendPinEmailCode(ViewerAccessRepository access) async {
    setState(() { _busy = true; _error = null; });
    try {
      await access.sendAdultPinEmailCode();
      if (mounted) setState(() { _emailCodeSent = true; _error = 'Código enviado para o e-mail cadastrado. Confira também o spam.'; });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changePin(ViewerAccessRepository access) async {
    if (_emailCodeController.text.trim().length != 6 || _currentPinController.text.length != 4 || _newPinController.text.length != 4) {
      setState(() => _error = 'Informe o código recebido no e-mail, o PIN atual e o novo PIN de quatro números.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await access.verifyAdultPinEmailCode(_emailCodeController.text);
      await access.changeAdultPin(currentPin: _currentPinController.text, newPin: _newPinController.text);
      if (mounted) {
        setState(() {
          _changingPin = false;
          _emailCodeSent = false;
          _emailCodeController.clear();
          _currentPinController.clear();
          _newPinController.clear();
          _error = 'PIN alterado após confirmação pelo e-mail.';
        });
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Bad state: ', ''));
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
        title: Text('Área +18', style: AppTypography.displayStyle(size: 19)),
      ),
      body: AnimatedBuilder(
        animation: access,
        builder: (context, _) {
          if (access.loading) return const Center(child: CircularProgressIndicator());
          if (!access.authenticated) {
            return Center(
              child: FilledButton(
                onPressed: () => context.go('/account'),
                style: FilledButton.styleFrom(backgroundColor: AppColors.lamp, foregroundColor: AppColors.ink),
                child: const Text('Entrar na conta'),
              ),
            );
          }
          if (_unlocked && !_changingPin) {
            return AdultCatalogView(
              onChangePin: () => setState(() { _changingPin = true; _emailCodeSent = false; _error = null; }),
            );
          }
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Insets.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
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
                      const Icon(Icons.lock_rounded, size: 40, color: AppColors.lamp),
                      const SizedBox(height: Insets.md),
                      Text('TELAVIVA +18', style: AppTypography.monoStyle(size: 11, letterSpacing: 2.5, color: AppColors.lamp)),
                      const SizedBox(height: Insets.sm),
                      Text(
                        _unlocked ? 'Acesso protegido' : 'Digite seu código',
                        textAlign: TextAlign.center,
                        style: AppTypography.displayStyle(size: 24),
                      ),
                      const SizedBox(height: Insets.md),
                      if (!_unlocked) ...[
                        TextField(
                          controller: _pinController,
                          autofocus: true,
                          obscureText: true,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          maxLength: 4,
                          textAlign: TextAlign.center,
                          style: AppTypography.displayStyle(size: 25, letterSpacing: 8),
                          decoration: const InputDecoration(hintText: '••••', counterText: '', border: OutlineInputBorder()),
                          onSubmitted: (_) => _verify(access),
                        ),
                        const SizedBox(height: Insets.md),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _busy ? null : () => _verify(access),
                            style: FilledButton.styleFrom(backgroundColor: AppColors.lamp, foregroundColor: AppColors.ink),
                            child: _busy ? const CircularProgressIndicator() : const Text('Entrar'),
                          ),
                        ),
                      ] else ...[
                        const Text(
                          'O PIN tem quatro números. Para alterá-lo, confirme sua identidade pelo e-mail cadastrado.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.screenDim, height: 1.5),
                        ),
                        const SizedBox(height: Insets.lg),
                        if (_changingPin) ...[
                          Text(
                            access.email == null || access.email!.trim().isEmpty
                                ? 'Sua conta precisa ter um e-mail confirmado para alterar o PIN.'
                                : 'Vamos enviar um código de confirmação para ' + access.email! + '. Digite esse código para autorizar a troca.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.screenDim, height: 1.5),
                          ),
                          const SizedBox(height: Insets.md),
                          if (!_emailCodeSent)
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: _busy || access.email == null || access.email!.trim().isEmpty
                                    ? null
                                    : () => _sendPinEmailCode(access),
                                child: _busy
                                    ? const CircularProgressIndicator()
                                    : const Text('Enviar código pelo e-mail'),
                              ),
                            )
                          else ...[
                            TextField(
                              controller: _emailCodeController,
                              obscureText: true,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.next,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              maxLength: 6,
                              decoration: const InputDecoration(labelText: 'Código recebido no e-mail', counterText: ''),
                            ),
                            const SizedBox(height: Insets.sm),
                            TextField(
                              controller: _currentPinController,
                              obscureText: true,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.next,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              maxLength: 4,
                              decoration: const InputDecoration(labelText: 'PIN atual (4 números)', counterText: ''),
                            ),
                            const SizedBox(height: Insets.sm),
                            TextField(
                              controller: _newPinController,
                              obscureText: true,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              maxLength: 4,
                              decoration: const InputDecoration(labelText: 'Novo PIN (4 números)', counterText: ''),
                            ),
                            const SizedBox(height: Insets.md),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: _busy ? null : () => _changePin(access),
                                child: _busy ? const CircularProgressIndicator() : const Text('Confirmar e salvar PIN'),
                              ),
                            ),
                            TextButton(
                              onPressed: _busy ? null : () => _sendPinEmailCode(access),
                              child: const Text('Enviar outro código'),
                            ),
                          ],
                        ] else
                          TextButton(
                            onPressed: () => setState(() { _changingPin = true; _error = null; }),
                            child: const Text('Alterar código'),
                          ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: Insets.md),
                        Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent)),
                      ],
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
