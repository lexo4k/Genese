import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/data/repositories/viewer_access_repository.dart';

/// Owner-only panel for account status, payments and 30-day access grants.
class ViewerAdminPage extends StatefulWidget {
  const ViewerAdminPage({super.key});
  @override
  State<ViewerAdminPage> createState() => _ViewerAdminPageState();
}

class _ViewerAdminPageState extends State<ViewerAdminPage> {
  late Future<List<Map<String, dynamic>>> _users;
  bool _busy = false;
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _users = context.read<ViewerAccessRepository>().loadAdminUsers();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() => _users = context.read<ViewerAccessRepository>().loadAdminUsers());
  }

  Future<void> _grant(String userId) async {
    setState(() => _busy = true);
    try {
      await context.read<ViewerAccessRepository>().grantThirtyDays(userId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('30 dias adicionados à conta.')));
        _reload();
      }
    } on Object catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _date(Object? value) {
    if (value is! String) return '—';
    final date = DateTime.tryParse(value);
    return date == null ? '—' : DateFormat('dd/MM/yyyy').format(date.toLocal());
  }

  String _money(Object? value) {
    if (value is! num) return '—';
    return 'R\$ ${(value / 100).toStringAsFixed(2).replaceAll('.', ',')}';
  }

  String _statusLabel(Object? value) => switch (value) {
    'trial' => 'Teste grátis',
    'manual' => 'Liberado manualmente',
    'vip' => 'VIP pago',
    'expired' => 'Expirado',
    _ => 'Indefinido',
  };

  @override
  Widget build(BuildContext context) {
    final access = context.read<ViewerAccessRepository>();
    if (!access.isAdmin) {
      return const Scaffold(backgroundColor: AppColors.ink, body: Center(child: Text('Acesso administrativo não autorizado.')));
    }
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.emulsion,
        title: Text('Administração VIP', style: AppTypography.displayStyle(size: 19)),
        actions: [IconButton(onPressed: _reload, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _users,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Center(child: Padding(
            padding: const EdgeInsets.all(Insets.lg),
            child: Text('Não foi possível carregar as contas: ${snapshot.error}'),
          ));
          final users = snapshot.data ?? const [];
          final query = _query.trim().toLowerCase();
          final filtered = users.where((user) {
            if (query.isEmpty) return true;
            final searchable = [
              user['name'], user['email'], user['phone'], user['id'],
            ].whereType<Object>().join(' ').toLowerCase();
            return searchable.contains(query);
          }).toList(growable: false);
          return ListView.separated(
            padding: const EdgeInsets.all(Insets.md),
            itemCount: filtered.length + 1,
            separatorBuilder: (_, __) => const SizedBox(height: Insets.sm),
            itemBuilder: (context, index) {
              if (index == 0) {
                return TextField(
                  controller: _search,
                  onChanged: (value) => setState(() => _query = value),
                  style: AppTypography.bodyStyle(size: 14, color: AppColors.emulsion),
                  decoration: InputDecoration(
                    hintText: 'Buscar por nome, e-mail, telefone ou ID',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isEmpty ? null : IconButton(
                      tooltip: 'Limpar busca',
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                    filled: true,
                    fillColor: AppColors.soot,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                );
              }
              if (filtered.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: Insets.xl),
                  child: Center(child: Text(users.isEmpty ? 'Nenhuma conta cadastrada.' : 'Nenhuma conta encontrada.')),
                );
              }
              final user = filtered[index - 1];
              final contact = user['email'] ?? user['phone'] ?? 'Sem contato';
              final payments = user['payments'] is List ? (user['payments'] as List).length : 0;
              return Container(
                padding: const EdgeInsets.all(Insets.md),
                decoration: BoxDecoration(color: AppColors.soot, borderRadius: BorderRadius.circular(15), border: Border.all(color: AppColors.ash)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text((user['name'] as String?)?.isNotEmpty == true ? user['name'] as String : 'Conta TelaViva', style: AppTypography.displayStyle(size: 17)),
                    const SizedBox(height: 4),
                    Text('$contact · ${user['id']}', style: AppTypography.monoStyle(size: 10, color: AppColors.screenDim)),
                    const SizedBox(height: Insets.sm),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        Text('Status: ${_statusLabel(user['status'])}', style: const TextStyle(color: AppColors.lamp)),
                        Text('Cadastro: ${_date(user['createdAt'])}'),
                        Text('Validade: ${_date(user['vipExpiresAt'])}'),
                        Text('Pagamentos confirmados: $payments'),
                        if ((user['manualGrantCount'] as num? ?? 0) > 0)
                          Text('Liberações manuais: ${user['manualGrantCount']} · última em ${_date(user['lastManualGrantAt'])}'),
                      ],
                    ),
                    if (user['payments'] is List && (user['payments'] as List).isNotEmpty) ...[
                      const SizedBox(height: Insets.sm),
                      Text('Histórico de pagamentos', style: AppTypography.monoStyle(size: 10, color: AppColors.lamp)),
                      const SizedBox(height: 4),
                      ...(user['payments'] as List).whereType<Map<dynamic, dynamic>>().map((payment) => Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          '${_money(payment['amount_minor'])} · ${_date(payment['paid_at'])} · ${payment['status']}',
                          style: AppTypography.bodyStyle(size: 12, color: AppColors.screenDim),
                        ),
                      )),
                    ],
                    const SizedBox(height: Insets.sm),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : () => _grant(user['id'] as String),
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text('Conceder +30 dias'),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
