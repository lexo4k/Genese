import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:telaviva/core/config/app_config.dart';

class ViewerAccessRepository extends ChangeNotifier {
  ViewerAccessRepository(this._preferences)
      : _auth = Dio(BaseOptions(
          baseUrl: AppConfig.supabaseUrl,
          headers: {
            'apikey': AppConfig.supabaseAnonKey,
            'accept': 'application/json',
          },
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 12),
        )),
        _media = Dio(BaseOptions(
          baseUrl: AppConfig.mediaSourceBaseUrl,
          headers: const {'accept': 'application/json'},
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 10),
        ));

  final SharedPreferences _preferences;
  final Dio _auth;
  final Dio _media;

  static const _accessKey = 'telaviva.viewer.access';
  static const _refreshKey = 'telaviva.viewer.refresh';

  String? _accessToken;
  String? _refreshToken;
  String? _pendingPhone;
  Map<String, dynamic>? _user;
  Map<String, dynamic>? _entitlement;
  bool _loading = true;
  String? _message;

  bool get loading => _loading;
  bool get authenticated => _accessToken != null && _user != null;
  bool get pendingPhone => _pendingPhone != null;
  String? get message => _message;
  String get displayName => (_user?['displayName'] as String?)?.trim() ?? '';
  String? get email => _user?['email'] as String?;
  String? get phone => _user?['phone'] as String?;
  String? get userId => _user?['id'] as String?;
  String? get expiresAt => _entitlement?['vip_expires_at'] as String?;
  DateTime? get expiryDate =>
      expiresAt == null ? null : DateTime.tryParse(expiresAt!);
  bool get active => expiryDate?.isAfter(DateTime.now().toUtc()) ?? false;
  bool get isTrial => _entitlement?['last_payment_at'] == null;
  bool get isAdmin => email?.toLowerCase() == 'telaviva09@gmail.com';
  int get daysRemaining {
    final expiry = expiryDate;
    if (expiry == null) return 0;
    final difference = expiry.difference(DateTime.now().toUtc()).inSeconds;
    return difference <= 0 ? 0 : (difference / 86400).ceil();
  }

  Future<void> initialize() async {
    try {
      final callback = Uri.splitQueryString(Uri.base.fragment);
      if (callback['access_token'] is String &&
          callback['refresh_token'] is String) {
        await _saveSession({
          'access_token': callback['access_token'],
          'refresh_token': callback['refresh_token'],
        });
      } else {
        _accessToken = _preferences.getString(_accessKey);
        _refreshToken = _preferences.getString(_refreshKey);
      }
      if (_accessToken != null) {
        await _loadViewer();
      }
    } on DioException catch (error) {
      if (error.response?.statusCode == 401 && _refreshToken != null) {
        try {
          await _refreshSession();
          await _loadViewer();
        } on Object {
          await _clearSession();
        }
      } else if (error.response?.statusCode == 401) {
        await _clearSession();
      } else {
        _message = _errorMessage(error);
      }
    } on Object catch (error) {
      _message = error.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> signUp({
    required String name,
    required String identifier,
    required String password,
  }) async {
    _setLoading(true);
    try {
      final value = identifier.trim();
      final phoneMode = _looksLikePhone(value);
      _pendingPhone = phoneMode ? value.replaceAll(RegExp(r'[^+0-9]'), '') : null;
      final body = <String, dynamic>{
        if (phoneMode) 'phone': value.replaceAll(RegExp(r'[^+0-9]'), ''),
        if (!phoneMode) 'email': value.toLowerCase(),
        'password': password,
        'data': {'full_name': name.trim(), 'application': 'telaviva'},
      };
      final response = await _auth.post<Map<String, dynamic>>(
        '/auth/v1/signup',
        queryParameters: {'redirect_to': 'https://lexo4k.github.io/Genese/account'},
        data: body,
      );
      final data = response.data ?? const <String, dynamic>{};
      if (data['access_token'] is String &&
          data['refresh_token'] is String) {
        await _saveSession(data);
        _pendingPhone = null;
        await _loadViewer();
        _message = 'Conta criada. Seu teste grátis de 30 dias já começou.';
      } else {
        _message = phoneMode
            ? 'Cadastro enviado. Confirme o código SMS para ativar sua conta.'
            : 'Cadastro enviado. Confirme o link recebido por e-mail e depois entre na conta.';
      }
    } on DioException catch (error) {
      _message = _errorMessage(error);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> verifyPhoneOtp(String code) async {
    final phone = _pendingPhone;
    if (phone == null) throw StateError('Não há confirmação de telefone pendente.');
    _setLoading(true);
    try {
      final response = await _auth.post<Map<String, dynamic>>(
        '/auth/v1/verify',
        data: {'phone': phone, 'token': code.trim(), 'type': 'sms'},
      );
      await _saveSession(response.data ?? const <String, dynamic>{});
      _pendingPhone = null;
      await _loadViewer();
      _message = 'Telefone confirmado. Seu teste grátis de 30 dias começou.';
    } on DioException catch (error) {
      _message = _errorMessage(error);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> signIn({
    required String identifier,
    required String password,
  }) async {
    _setLoading(true);
    try {
      final value = identifier.trim();
      final phoneMode = _looksLikePhone(value);
      final response = await _auth.post<Map<String, dynamic>>(
        '/auth/v1/token',
        queryParameters: {'grant_type': 'password'},
        data: {
          if (phoneMode) 'phone': value.replaceAll(RegExp(r'[^+0-9]'), ''),
          if (!phoneMode) 'email': value.toLowerCase(),
          'password': password,
        },
      );
      final data = response.data ?? const <String, dynamic>{};
      await _saveSession(data);
      await _loadViewer();
      _message = 'Acesso confirmado.';
    } on DioException catch (error) {
      _message = _errorMessage(error);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> _saveSession(Map<String, dynamic> data) async {
    final access = data['access_token'];
    final refresh = data['refresh_token'];
    if (access is! String || refresh is! String) {
      throw StateError('A autenticação não retornou uma sessão válida.');
    }
    _accessToken = access;
    _refreshToken = refresh;
    await _preferences.setString(_accessKey, access);
    await _preferences.setString(_refreshKey, refresh);
  }

  Future<void> _refreshSession() async {
    final refresh = _refreshToken;
    if (refresh == null) throw StateError('Sessão expirada.');
    final response = await _auth.post<Map<String, dynamic>>(
      '/auth/v1/token',
      queryParameters: {'grant_type': 'refresh_token'},
      data: {'refresh_token': refresh},
    );
    await _saveSession(response.data ?? const <String, dynamic>{});
  }

  Future<void> _loadViewer() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta.');
    final authOptions = Options(headers: {'Authorization': 'Bearer $token'});
    final userResponse = await _auth.get<Map<String, dynamic>>(
      '/auth/v1/user',
      options: authOptions,
    );
    final authUser = userResponse.data;
    if (authUser == null || authUser['id'] is! String) {
      throw StateError('Não foi possível validar sua conta.');
    }

    final entitlementResponse = await _auth.get<List<dynamic>>(
      '/rest/v1/viewer_entitlements',
      queryParameters: {
        'select': 'trial_started_at,vip_expires_at,last_payment_at',
        'user_id': 'eq.${authUser['id']}',
      },
      options: authOptions,
    );
    final rows = entitlementResponse.data ?? const [];
    if (rows.isEmpty || rows.first is! Map) {
      throw StateError('A validade VIP desta conta ainda não foi criada.');
    }

    final metadata = authUser['user_metadata'];
    _user = {
      'id': authUser['id'],
      'email': authUser['email'],
      'phone': authUser['phone'],
      'displayName': metadata is Map ? (metadata['full_name'] ?? '') : '',
    };
    _entitlement = Map<String, dynamic>.from(rows.first as Map);
  }

  Future<String> createCheckout() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta para continuar.');
    final response = await _auth.post<Map<String, dynamic>>(
      '/functions/v1/telaviva-checkout',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final url = response.data?['url'];
    if (url is! String || !url.startsWith('https://')) {
      throw StateError('O checkout não retornou um endereço válido.');
    }
    return url;
  }

  Future<List<Map<String, dynamic>>> loadAdminUsers() async {
    final token = _accessToken;
    if (token == null || !isAdmin) {
      throw StateError('Acesso administrativo não autorizado.');
    }
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-admin',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final users = response.data?['users'];
    if (users is! List) return const [];
    return users
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<void> grantThirtyDays(String viewerId, {String note = ''}) async {
    final token = _accessToken;
    if (token == null || !isAdmin) {
      throw StateError('Acesso administrativo não autorizado.');
    }
    await _auth.post<Map<String, dynamic>>(
      '/functions/v1/telaviva-admin',
      data: {'userId': viewerId, 'note': note},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
  }

  Future<void> refreshViewer() async {
    if (_accessToken == null) return;
    try {
      await _loadViewer();
    } on DioException catch (error) {
      if (error.response?.statusCode == 401 && _refreshToken != null) {
        await _refreshSession();
        await _loadViewer();
      } else {
        rethrow;
      }
    }
    notifyListeners();
  }

  Future<void> signOut() async {
    final token = _accessToken;
    if (token != null) {
      try {
        await _auth.post<void>(
          '/auth/v1/logout',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      } on Object {
        // Local credentials are cleared even if the network is unavailable.
      }
    }
    await _clearSession();
    notifyListeners();
  }

  Future<void> _clearSession() async {
    _accessToken = null;
    _refreshToken = null;
    _user = null;
    _entitlement = null;
    _pendingPhone = null;
    await _preferences.remove(_accessKey);
    await _preferences.remove(_refreshKey);
  }

  void _setLoading(bool value) {
    _loading = value;
    notifyListeners();
  }

  bool _looksLikePhone(String value) =>
      RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(value.replaceAll(RegExp(r'[\s().-]'), ''));

  String _errorMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map) {
      final message = data['msg'] ?? data['message'] ?? data['error_description'] ?? data['error'];
      if (message is String && message.trim().isNotEmpty) return message;
    }
    return error.message ?? 'Não foi possível concluir a solicitação.';
  }
}
