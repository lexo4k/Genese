import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:telaviva/core/config/app_config.dart';

/// Maintains the viewer's Supabase session and server-authoritative VIP status.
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
        ));

  final SharedPreferences _preferences;
  final Dio _auth;

  static const _accessKey = 'telaviva.viewer.access';
  static const _refreshKey = 'telaviva.viewer.refresh';
  static const _identifierKey = 'telaviva.viewer.identifier';
  static const _pendingEmailKey = 'telaviva.viewer.pending_email';
  static const _deviceIdKey = 'telaviva.viewer.device_id';
  // Signup stays on the account page; password recovery has its own secure callback.
  static const _accountRedirect = 'https://telaviva.dev.br/account';
  static const _passwordRecoveryRedirect = 'https://telaviva.dev.br/redefinir-senha';

  String? _accessToken;
  String? _refreshToken;
  String? _pendingPhone;
  String? _pendingEmail;
  String? _pendingContactPhone;
  String? _pendingContactEmail;
  String? _pendingRecoveryPhone;
  Map<String, dynamic>? _user;
  Map<String, dynamic>? _entitlement;
  bool _serverActive = false;
  Duration _serverClockOffset = Duration.zero;
  Timer? _entitlementRefreshTimer;
  Timer? _deviceHeartbeatTimer;
  bool _deviceHeartbeatInFlight = false;
  bool _passwordRecoveryPending = false;
  bool _loading = true;
  bool _deviceAuthorized = false;
  bool _deviceLimitReached = false;
  int? _currentDeviceSlot;
  String? _deviceId;
  String? _message;

  bool get loading => _loading;
  bool get deviceAuthorized => _deviceAuthorized;
  bool get deviceLimitReached => _deviceLimitReached;
  int? get currentDeviceSlot => _currentDeviceSlot;
  String? get currentDeviceId => _deviceId;
  bool get canWatch => active && _deviceAuthorized;
  bool get authenticated => _accessToken != null && _user != null;
  bool get pendingPhone => _pendingPhone != null;
  bool get pendingContactPhone => _pendingContactPhone != null;
  bool get pendingContactEmail => _pendingContactEmail != null;
  bool get pendingPhoneRecovery => _pendingRecoveryPhone != null;
  bool get pendingEmailConfirmation => _pendingEmail != null;
  String? get pendingEmail => _pendingEmail;
  String? get message => _message;
  String get displayName => (_user?['displayName'] as String?)?.trim() ?? '';
  String? get email => _user?['email'] as String?;
  String get rememberedIdentifier =>
      _preferences.getString(_identifierKey) ?? '';
  String? get phone => _user?['phone'] as String?;
  String? get userId => _user?['id'] as String?;
  String? get expiresAt => _entitlement?['vip_expires_at'] as String?;
  DateTime? get expiryDate =>
      expiresAt == null ? null : DateTime.tryParse(expiresAt!);
  bool get active => _serverActive &&
      (expiryDate?.isAfter(DateTime.now().toUtc().add(_serverClockOffset)) ?? false);
  bool get passwordRecoveryPending => _passwordRecoveryPending;
  bool get isManualGrant => _entitlement?['access_source'] == 'manual';
  bool get isTrial => _entitlement?['access_source'] == 'trial' ||
      (_entitlement?['access_source'] == null && _entitlement?['last_payment_at'] == null);
  bool get isAdmin => email?.toLowerCase() == 'telaviva09@gmail.com';
  bool get hasBillingCustomer => (_entitlement?['stripe_customer_id'] as String?)?.isNotEmpty == true;
  bool get hasSubscription => const ['active', 'trialing', 'past_due', 'incomplete']
      .contains(_entitlement?['stripe_subscription_status']);
  int get daysRemaining {
    final expiry = expiryDate;
    if (expiry == null) return 0;
    final difference = expiry.difference(DateTime.now().toUtc().add(_serverClockOffset)).inSeconds;
    return difference <= 0 ? 0 : (difference / 86400).ceil();
  }

  Future<void> initialize() async {
    try {
      final isPasswordRecoveryRoute =
          Uri.base.path == '/redefinir-senha' ||
          Uri.base.path.endsWith('/redefinir-senha');
      final query = Uri.base.queryParameters;
      final rawFragment = Uri.base.fragment;
      final fragment = rawFragment.isEmpty || !rawFragment.contains('=')
          ? <String, String>{}
          : Uri.splitQueryString(
              rawFragment.startsWith('?')
                  ? rawFragment.substring(1)
                  : rawFragment,
            );

      // Supabase may return the recovery session in the URL fragment
      // (implicit flow), a token_hash (email template flow), or a PKCE code.
      final callback = <String, String>{
        ...query,
        ...fragment,
      };

      final errorDescription = callback['error_description'];
      if (errorDescription != null && errorDescription.isNotEmpty) {
        _message = errorDescription.replaceAll('+', ' ');
      } else {
        final accessToken = callback['access_token'];
        final refreshToken = callback['refresh_token'];

        if (accessToken != null && refreshToken != null) {
          // Supabase implicit-flow callbacks may omit the type field in some
          // configured email templates. A valid session arriving at the
          // dedicated recovery URL is unambiguously a password-reset session.
          _passwordRecoveryPending =
              callback['type'] == 'recovery' || isPasswordRecoveryRoute;
          await _saveSession({
            'access_token': accessToken,
            'refresh_token': refreshToken,
          });
        } else if (callback['token_hash'] is String) {
          final type =
              callback['type'] ?? (isPasswordRecoveryRoute ? 'recovery' : 'signup');

          final response = await _auth.post<Map<String, dynamic>>(
            '/auth/v1/verify',
            data: {
              'token_hash': callback['token_hash'],
              'type': type,
            },
          );

          final data = response.data ?? const <String, dynamic>{};

          if (data['access_token'] is String &&
              data['refresh_token'] is String) {
            _passwordRecoveryPending = type == 'recovery';
            await _saveSession(data);
          } else {
            _message = 'O link foi processado, mas não retornou uma sessão válida. Entre na sua conta.';
          }
        } else if (callback['code'] is String) {
          // PKCE email links return a one-time code instead of access tokens.
          // Exchange it for a session before rendering the reset form.
          final response = await _auth.post<Map<String, dynamic>>(
            '/auth/v1/token',
            queryParameters: {'grant_type': 'pkce'},
            data: {'auth_code': callback['code']},
          );

          final data = response.data ?? const <String, dynamic>{};
          if (data['access_token'] is String &&
              data['refresh_token'] is String) {
            _passwordRecoveryPending = isPasswordRecoveryRoute;
            await _saveSession(data);
          } else {
            _message = 'Não foi possível validar o link de recuperação. Solicite um novo e-mail.';
          }
        } else {
          _pendingEmail = _preferences.getString(_pendingEmailKey);
          _accessToken = _preferences.getString(_accessKey);
          _refreshToken = _preferences.getString(_refreshKey);
        }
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
    final value = identifier.trim();
    _setLoading(true);
    try {
      final phoneMode = _looksLikePhone(value);
      _pendingPhone = phoneMode ? value.replaceAll(RegExp(r'[^+0-9]'), '') : null;
      _pendingEmail = phoneMode ? null : value.toLowerCase();
      final body = <String, dynamic>{
        if (phoneMode) 'phone': value.replaceAll(RegExp(r'[^+0-9]'), ''),
        if (!phoneMode) 'email': value.toLowerCase(),
        'password': password,
        'data': {'full_name': name.trim(), 'application': 'telaviva'},
      };
      final response = await _auth.post<Map<String, dynamic>>(
        '/auth/v1/signup',
        queryParameters: {'redirect_to': _accountRedirect},
        data: body,
      );
      final data = response.data ?? const <String, dynamic>{};
      await _rememberIdentifier(value);
      if (_pendingEmail != null) {
        await _preferences.setString(_pendingEmailKey, _pendingEmail!);
      } else {
        await _preferences.remove(_pendingEmailKey);
      }
      final responseUser = data['user'];
      final identities = responseUser is Map ? responseUser['identities'] : null;
      final accountAlreadyExists =
          !phoneMode && identities is List && identities.isEmpty;

      if (accountAlreadyExists) {
        _pendingEmail = null;
        await _preferences.remove(_pendingEmailKey);
        _message =
            'Este e-mail já possui uma conta. Entre com sua senha ou use “Esqueci minha senha” para recuperar o acesso.';
      } else if (data['access_token'] is String &&
          data['refresh_token'] is String) {
        await _saveSession(data);
        _pendingPhone = null;
        _pendingEmail = null;
        await _preferences.remove(_pendingEmailKey);
        await _loadViewer();
        _message = 'Conta criada. Seu teste grátis de 7 dias já começou.';
      } else {
        _message = phoneMode
            ? 'Cadastro enviado. Confirme o código SMS para ativar sua conta.'
            : 'Se este e-mail ainda não estiver cadastrado, enviaremos um link de confirmação. Confira também o spam.';
      }
    } on DioException catch (error) {
      _message = _errorMessage(error);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> resendEmailConfirmation({required String email}) async {
    final value = email.trim().toLowerCase();
    if (value.isEmpty || !value.contains('@')) {
      throw ArgumentError('Informe o e-mail usado no cadastro.');
    }
    _setLoading(true);
    try {
      await _auth.post<void>(
        '/auth/v1/resend',
        queryParameters: {'redirect_to': _accountRedirect},
        data: {'type': 'signup', 'email': value},
      );
      _pendingEmail = value;
      await _preferences.setString(_pendingEmailKey, value);
      _message = 'Solicitação recebida. Se a conta ainda não estiver confirmada, o link será enviado para o e-mail informado. Confira também o spam.';
    } on DioException catch (error) {
      _message = _errorMessage(error);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> clearPendingEmailConfirmation() async {
    _pendingEmail = null;
    await _preferences.remove(_pendingEmailKey);
    notifyListeners();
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
      _message = 'Telefone confirmado. Seu teste grátis de 7 dias começou.';
    } on DioException catch (error) {
      _message = _errorMessage(error);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> requestPasswordReset({required String identifier}) async {
    final value = identifier.trim().toLowerCase();
    if (value.isEmpty) throw ArgumentError('Informe o e-mail ou telefone da conta.');
    _setLoading(true);
    try {
      final phoneMode = _looksLikePhone(value);
      await _auth.post<void>(
        '/auth/v1/recover',
        queryParameters: phoneMode ? null : {'redirect_to': _passwordRecoveryRedirect},
        data: phoneMode
            ? {'phone': value.replaceAll(RegExp(r'[^+0-9]'), '')}
            : {'email': value},
      );
      _pendingRecoveryPhone = phoneMode ? value.replaceAll(RegExp(r'[^+0-9]'), '') : null;
      _message = phoneMode
          ? 'Solicitação de recuperação registrada. Confira as mensagens SMS do número informado.'
          : 'Solicitação de recuperação registrada. Confira a caixa de entrada e o spam do e-mail informado.';
    } on DioException catch (error) {
      _message = _errorMessage(error);
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> addEmailToAccount({required String email}) async {
    final value = email.trim().toLowerCase();
    if (!authenticated) throw StateError('Entre na conta antes de adicionar um e-mail.');
    if (!value.contains('@')) throw ArgumentError('Informe um e-mail válido.');
    _setLoading(true);
    try {
      await _auth.put<void>('/auth/v1/user', data: {'email': value},
        options: Options(headers: {'Authorization': 'Bearer $_accessToken'}));
      _pendingContactEmail = value;
      _message = 'Enviamos uma confirmação para $value. O e-mail só será associado após a confirmação.';
    } on DioException catch (error) {
      _message = _errorMessage(error); rethrow;
    } finally { _setLoading(false); }
  }

  Future<void> addPhoneToAccount({required String phone}) async {
    final value = phone.replaceAll(RegExp(r'[\s().-]'), '');
    if (!authenticated) throw StateError('Entre na conta antes de adicionar um telefone.');
    if (!_looksLikePhone(value)) throw ArgumentError('Use o telefone com código do país, por exemplo +5511999999999.');
    _setLoading(true);
    try {
      await _auth.put<void>('/auth/v1/user', data: {'phone': value},
        options: Options(headers: {'Authorization': 'Bearer $_accessToken'}));
      _pendingContactPhone = value;
      _message = 'Código SMS enviado para $value. Confirme para associar o telefone à sua conta.';
    } on DioException catch (error) {
      _message = _errorMessage(error); rethrow;
    } finally { _setLoading(false); }
  }

  Future<void> verifyContactOtp(String code, {required bool phone}) async {
    final identifier = phone ? _pendingContactPhone : _pendingContactEmail;
    if (identifier == null) throw StateError('Não há alteração de contato pendente.');
    _setLoading(true);
    try {
      final response = await _auth.post<Map<String, dynamic>>('/auth/v1/verify',
        data: {
          if (phone) 'phone': identifier else 'email': identifier,
          'token': code.trim(),
          'type': phone ? 'phone_change' : 'email_change',
        });
      final data = response.data ?? const <String, dynamic>{};
      if (data['access_token'] is String && data['refresh_token'] is String) {
        await _saveSession(data);
      }
      if (phone) { _pendingContactPhone = null; } else { _pendingContactEmail = null; }
      await _loadViewer();
      _message = phone ? 'Telefone confirmado e vinculado à mesma conta.' : 'E-mail confirmado. Ele agora é o contato principal da conta.';
    } on DioException catch (error) {
      _message = _errorMessage(error); rethrow;
    } finally { _setLoading(false); }
  }

  Future<void> verifyPhoneRecoveryOtp(String code) async {
    final phone = _pendingRecoveryPhone;
    if (phone == null) throw StateError('Não há recuperação por SMS pendente.');
    _setLoading(true);
    try {
      final response = await _auth.post<Map<String, dynamic>>('/auth/v1/verify',
        data: {'phone': phone, 'token': code.trim(), 'type': 'recovery'});
      await _saveSession(response.data ?? const <String, dynamic>{});
      _passwordRecoveryPending = true;
      _pendingRecoveryPhone = null;
      _message = 'Código confirmado. Agora defina uma nova senha.';
    } on DioException catch (error) {
      _message = _errorMessage(error); rethrow;
    } finally { _setLoading(false); }
  }

  Future<void> updatePassword({required String password}) async {
    if (!_passwordRecoveryPending || _accessToken == null) {
      throw StateError('Abra primeiro o link de recuperação enviado por e-mail.');
    }
    if (password.trim().length < 8) {
      throw ArgumentError('A nova senha precisa ter pelo menos 8 caracteres.');
    }
    _setLoading(true);
    try {
      await _auth.put<void>(
        '/auth/v1/user',
        data: {'password': password},
        options: Options(headers: {'Authorization': 'Bearer $_accessToken'}),
      );
      // The password update is already committed by Supabase at this point.
      // Do not make success depend on the separate VIP-status endpoint: if that
      // endpoint is temporarily unavailable, the UI must not ask for another
      // recovery link after the password has already changed.
      _passwordRecoveryPending = false;
      _message = 'Senha atualizada com sucesso. Agora você já pode entrar no TelaViva.';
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
    final value = identifier.trim();
    _setLoading(true);
    try {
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
      await _rememberIdentifier(value);
      await _saveSession(data);
      await _loadViewer();
      _message = 'Acesso confirmado.';
    } on DioException catch (error) {
      _message = _errorMessage(error);
      if ((_message ?? '').toLowerCase().contains('confirme o e-mail')) {
        _pendingEmail = value;
        await _preferences.setString(_pendingEmailKey, value);
      }
      rethrow;
    } finally {
      _setLoading(false);
    }
  }

  Future<void> _rememberIdentifier(String identifier) async {
    final value = identifier.trim();
    if (value.isNotEmpty) {
      await _preferences.setString(_identifierKey, value);
    }
  }

  Future<void> clearRememberedIdentifier() async {
    await _preferences.remove(_identifierKey);
    notifyListeners();
  }

  Future<void> _saveSession(Map<String, dynamic> data) async {
    final access = data['access_token'];
    final refresh = data['refresh_token'];
    if (access is! String || refresh is! String) {
      throw StateError('A autenticação não retornou uma sessão válida.');
    }
    _accessToken = access;
    _refreshToken = refresh;
    _pendingEmail = null;
    await _preferences.remove(_pendingEmailKey);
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


  Future<String> createCheckoutSession() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta para assinar o TelaViva VIP.');
    final response = await _auth.post<Map<String, dynamic>>(
      '/functions/v1/telaviva-checkout',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final url = response.data?['url'];
    if (url is! String || url.isEmpty) {
      throw StateError('O checkout não retornou um endereço válido.');
    }
    return url;
  }

  Future<String> createPixCheckoutSession() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta para pagar com Pix.');
    final response = await _auth.post<Map<String, dynamic>>(
      '/functions/v1/telaviva-pix-checkout',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final url = response.data?['url'];
    if (url is! String || url.isEmpty) {
      throw StateError('O checkout Pix não retornou um endereço válido.');
    }
    return url;
  }

  Future<String> createCustomerPortalSession() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta para gerenciar a assinatura.');
    final response = await _auth.post<Map<String, dynamic>>(
      '/functions/v1/telaviva-portal',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final url = response.data?['url'];
    if (url is! String || url.isEmpty) {
      throw StateError('O gerenciamento da assinatura não retornou um endereço válido.');
    }
    return url;
  }


  Future<String> _getStableDeviceId() async {
    if (_deviceId != null) return _deviceId!;
    final saved = _preferences.getString(_deviceIdKey);
    if (saved != null && saved.length >= 16) {
      _deviceId = saved;
      return saved;
    }
    final random = math.Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join();
    final id = '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
    _deviceId = id;
    await _preferences.setString(_deviceIdKey, id);
    return id;
  }

  Future<Map<String, String>> _readDeviceMetadata() async {
    final plugin = DeviceInfoPlugin();
    if (kIsWeb) {
      final info = await plugin.webBrowserInfo;
      final browser = info.browserName.name;
      return {
        'deviceName': 'Navegador $browser',
        'platform': 'Web',
        'deviceModel': browser,
      };
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        final info = await plugin.androidInfo;
        final manufacturer = info.manufacturer.trim();
        final model = info.model.trim();
        final name = [manufacturer, model].where((part) => part.isNotEmpty).join(' ');
        final isTv = info.systemFeatures.contains('android.software.leanback') ||
            info.systemFeatures.contains('android.hardware.type.television');
        return {
          'deviceName': name.isEmpty ? (isTv ? 'Android TV' : 'Android') : name,
          'platform': isTv ? 'Android TV' : 'Android',
          'deviceModel': model,
        };
      case TargetPlatform.iOS:
        final info = await plugin.iosInfo;
        return {
          'deviceName': info.name,
          'platform': 'iOS',
          'deviceModel': info.model,
        };
      case TargetPlatform.macOS:
        final info = await plugin.macOsInfo;
        return {
          'deviceName': info.computerName,
          'platform': 'macOS',
          'deviceModel': info.model,
        };
      case TargetPlatform.windows:
        final info = await plugin.windowsInfo;
        return {
          'deviceName': info.computerName,
          'platform': 'Windows',
          'deviceModel': info.productName,
        };
      case TargetPlatform.linux:
        final info = await plugin.linuxInfo;
        return {
          'deviceName': info.prettyName,
          'platform': 'Linux',
          'deviceModel': info.machineId ?? 'Linux',
        };
      case TargetPlatform.fuchsia:
        return {
          'deviceName': 'Dispositivo Fuchsia',
          'platform': 'Fuchsia',
          'deviceModel': 'Fuchsia',
        };
    }
  }

  void _startDeviceHeartbeat() {
    _deviceHeartbeatTimer?.cancel();
    _deviceHeartbeatTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_checkCurrentDeviceAuthorization()),
    );
  }

  Future<void> _checkCurrentDeviceAuthorization() async {
    if (_deviceHeartbeatInFlight ||
        !_deviceAuthorized ||
        _accessToken == null ||
        _deviceId == null) return;
    _deviceHeartbeatInFlight = true;
    try {
      await _auth.post<Map<String, dynamic>>(
        '/functions/v1/telaviva-device-slots',
        data: {'action': 'check', 'deviceId': _deviceId},
        options: Options(headers: {'Authorization': 'Bearer $_accessToken'}),
      );
    } on DioException catch (error) {
      if (error.response?.statusCode == 403) {
        await _clearSession();
        _deviceAuthorized = false;
        _currentDeviceSlot = null;
        _message = 'Este aparelho foi desconectado pelo titular da conta.';
        notifyListeners();
      } else if (error.response?.statusCode == 401 && _refreshToken != null) {
        try {
          await _refreshSession();
          await _auth.post<Map<String, dynamic>>(
            '/functions/v1/telaviva-device-slots',
            data: {'action': 'check', 'deviceId': _deviceId},
            options: Options(headers: {'Authorization': 'Bearer $_accessToken'}),
          );
        } on DioException catch (retryError) {
          if (retryError.response?.statusCode == 403) {
            await _clearSession();
            _deviceAuthorized = false;
            _currentDeviceSlot = null;
            _message = 'Este aparelho foi desconectado pelo titular da conta.';
            notifyListeners();
          }
        } on Object {
          // A transient network error must not sign out an authorized device.
        }
      }
    } on Object {
      // A transient network error must not sign out an authorized device.
    } finally {
      _deviceHeartbeatInFlight = false;
    }
  }

  Future<void> _registerCurrentDevice() async {
    final token = _accessToken;
    if (token == null) {
      _deviceAuthorized = false;
      _currentDeviceSlot = null;
      _deviceLimitReached = false;
      return;
    }
    try {
      final deviceId = await _getStableDeviceId();
      final metadata = await _readDeviceMetadata();
      final response = await _auth.post<Map<String, dynamic>>(
        '/functions/v1/telaviva-device-slots',
        data: {'action': 'claim', 'deviceId': deviceId, ...metadata},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      final device = response.data?['device'];
      _deviceAuthorized = device is Map && device['ok'] == true;
      _currentDeviceSlot = device is Map ? int.tryParse('${device['slot']}') : null;
      _deviceLimitReached = false;
      if (_deviceAuthorized) {
        _startDeviceHeartbeat();
      } else {
        _deviceHeartbeatTimer?.cancel();
        _deviceHeartbeatTimer = null;
      }
    } on DioException catch (error) {
      _deviceAuthorized = false;
      _currentDeviceSlot = null;
      _deviceLimitReached = error.response?.statusCode == 409;
      _deviceHeartbeatTimer?.cancel();
      _deviceHeartbeatTimer = null;
    } on Object {
      _deviceAuthorized = false;
      _currentDeviceSlot = null;
      _deviceLimitReached = false;
      _deviceHeartbeatTimer?.cancel();
      _deviceHeartbeatTimer = null;
    }
    notifyListeners();
  }

  Future<List<Map<String, dynamic>>> loadDeviceSlots() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na conta para consultar os aparelhos.');
    final response = await _auth.post<Map<String, dynamic>>(
      '/functions/v1/telaviva-device-slots',
      data: {'action': 'list'},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final devices = response.data?['devices'];
    if (devices is! List) return const [];
    return devices
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<void> releaseDeviceSlot(int slot) async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na conta para liberar um aparelho.');
    if (![1, 2, 3].contains(slot)) throw ArgumentError('Aparelho inválido.');
    await _auth.post<void>(
      '/functions/v1/telaviva-device-slots',
      data: {'action': 'release', 'slot': slot},
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    if (_currentDeviceSlot == slot) {
      _deviceAuthorized = false;
      _currentDeviceSlot = null;
      _deviceHeartbeatTimer?.cancel();
      _deviceHeartbeatTimer = null;
    }
    notifyListeners();
  }

  Future<void> verifyAdultPin(String pin) async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta para acessar a área +18.');
    try {
      await _auth.post<void>(
        '/functions/v1/telaviva-adult-pin',
        data: {'action': 'verify', 'pin': pin},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map && data['error'] is String) {
        throw StateError(data['error'] as String);
      }
      rethrow;
    }
  }

  Future<void> sendAdultPinEmailCode() async {
    final address = email?.trim().toLowerCase() ?? '';
    if (address.isEmpty || !address.contains('@')) {
      throw StateError('Adicione um e-mail confirmado à sua conta antes de alterar o PIN.');
    }
    try {
      await _auth.post<void>(
        '/auth/v1/otp',
        data: {'email': address, 'create_user': false},
      );
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map && data['msg'] is String) {
        throw StateError(data['msg'] as String);
      }
      throw StateError(_errorMessage(error));
    }
  }

  Future<void> verifyAdultPinEmailCode(String code) async {
    final address = email?.trim().toLowerCase() ?? '';
    if (address.isEmpty || !address.contains('@')) {
      throw StateError('Sua conta não possui um e-mail confirmado.');
    }
    if (!RegExp(r'^\d{6}$').hasMatch(code.trim())) {
      throw ArgumentError('Digite o código de seis números recebido por e-mail.');
    }
    try {
      final response = await _auth.post<Map<String, dynamic>>(
        '/auth/v1/verify',
        data: {'email': address, 'token': code.trim(), 'type': 'email'},
      );
      final data = response.data ?? const <String, dynamic>{};
      await _saveSession(data);
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map && data['msg'] is String) {
        throw StateError(data['msg'] as String);
      }
      throw StateError(_errorMessage(error));
    }
  }

  Future<void> changeAdultPin({
    required String currentPin,
    required String newPin,
  }) async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta para alterar o código.');
    if (currentPin.length != 4 || !RegExp(r'^\d{4}').hasMatch(currentPin) ||
        newPin.length != 4 || !RegExp(r'^\d{4}').hasMatch(newPin)) {
      throw ArgumentError('O PIN atual e o novo PIN precisam ter quatro números.');
    }
    try {
      await _auth.post<void>(
        '/functions/v1/telaviva-adult-pin',
        data: {'action': 'change', 'pin': currentPin, 'newPin': newPin},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map && data['error'] is String) {
        throw StateError(data['error'] as String);
      }
      rethrow;
    }
  }

  Future<void> _loadViewer() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta.');
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-status',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = response.data ?? const <String, dynamic>{};
    final user = data['user'];
    final entitlement = data['entitlement'];
    if (user is! Map || entitlement is! Map) {
      throw StateError('Não foi possível carregar a validade VIP.');
    }
    _user = Map<String, dynamic>.from(user);
    _entitlement = Map<String, dynamic>.from(entitlement);
    _serverActive = data['active'] == true;
    final serverTime = data['serverTime'];
    final parsedServerTime =
        serverTime is String ? DateTime.tryParse(serverTime) : null;
    _serverClockOffset = parsedServerTime == null
        ? Duration.zero
        : parsedServerTime.toUtc().difference(DateTime.now().toUtc());
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) async {
        try {
          await refreshViewer();
        } on Object {
          // Keep the server-synced expiry as a local fallback and retry next cycle.
        }
      },
    );
    await _registerCurrentDevice();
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
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<void> recordPlaybackEvent({
    required String eventType,
    required String sessionId,
    required String contentId,
    required String contentTitle,
    required String mediaType,
    required int positionSeconds,
    required int durationSeconds,
  }) async {
    final token = _accessToken;
    if (token == null || !_deviceAuthorized || !_serverActive) return;
    try {
      await _auth.post<Map<String, dynamic>>(
        '/functions/v1/telaviva-analytics',
        data: {
          'eventType': eventType,
          'sessionId': sessionId,
          'contentId': contentId,
          'contentTitle': contentTitle,
          'mediaType': mediaType,
          'positionSeconds': positionSeconds.clamp(0, 604800),
          'durationSeconds': durationSeconds.clamp(0, 604800),
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on Object {
      // Analytics is best-effort and must never interrupt playback.
    }
  }

  Future<Map<String, dynamic>> loadAdminAnalytics() async {
    final token = _accessToken;
    if (token == null || !isAdmin) {
      throw StateError('Acesso administrativo não autorizado.');
    }
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-analytics',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return Map<String, dynamic>.from(response.data ?? const <String, dynamic>{});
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

  Future<void> signOutLocally() async {
    await _clearSession();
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
    _serverActive = false;
    _serverClockOffset = Duration.zero;
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = null;
    _deviceHeartbeatTimer?.cancel();
    _deviceHeartbeatTimer = null;
    _deviceAuthorized = false;
    _deviceLimitReached = false;
    _currentDeviceSlot = null;
    _pendingPhone = null;
    _pendingEmail = null;
    _pendingContactPhone = null;
    _pendingContactEmail = null;
    _pendingRecoveryPhone = null;
    _passwordRecoveryPending = false;
    await _preferences.remove(_pendingEmailKey);
    await _preferences.remove(_accessKey);
    await _preferences.remove(_refreshKey);
  }

  @override
  void dispose() {
    _entitlementRefreshTimer?.cancel();
    _deviceHeartbeatTimer?.cancel();
    _auth.close();
    super.dispose();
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
      for (final key in const ['msg', 'message', 'error_description', 'error', 'details', 'hint']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) {
          final normalized = value.trim();
          final lower = normalized.toLowerCase();
          if (lower == 'invalid login credentials') {
            return 'E-mail/telefone ou senha incorretos. Confira os dados e tente novamente.';
          }
          if (lower.contains('email not confirmed')) {
            return 'Confirme o e-mail recebido antes de entrar.';
          }
          if (lower.contains('user already registered')) {
            return 'Esta conta já existe. Entre com sua senha.';
          }
          if (lower.contains('password should be at least')) {
            return 'A senha precisa ter pelo menos 8 caracteres.';
          }
          return normalized;
        }
      }
    }
    final status = error.response?.statusCode;
    if (status == 400) {
      return 'O servidor recusou os dados enviados. Confira o e-mail/telefone e a senha e tente novamente.';
    }
    if (status == 401) return 'Sua sessão expirou. Entre novamente.';
    if (status == 403) return 'Esta conta ainda não tem acesso ativo. Entre em contato com o atendimento.';
    if (status != null && status >= 500) {
      return 'O serviço de contas está temporariamente indisponível. Tente novamente em instantes.';
    }
    return 'Não foi possível concluir a solicitação. Verifique sua conexão e tente novamente.';
  }
}
).hasMatch(code.trim())) {
      throw ArgumentError('Digite o código de seis números recebido por e-mail.');
    }
    try {
      final response = await _auth.post<Map<String, dynamic>>(
        '/auth/v1/verify',
        data: {'email': address, 'token': code.trim(), 'type': 'email'},
      );
      final data = response.data ?? const <String, dynamic>{};
      await _saveSession(data);
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map && data['msg'] is String) {
        throw StateError(data['msg'] as String);
      }
      throw StateError(_errorMessage(error));
    }
  }

  Future<void> changeAdultPin({required String newPin}) async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta para alterar o código.');
    if (!RegExp(r'^\\d{4}
  Future<void> _loadViewer() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta.');
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-status',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = response.data ?? const <String, dynamic>{};
    final user = data['user'];
    final entitlement = data['entitlement'];
    if (user is! Map || entitlement is! Map) {
      throw StateError('Não foi possível carregar a validade VIP.');
    }
    _user = Map<String, dynamic>.from(user);
    _entitlement = Map<String, dynamic>.from(entitlement);
    _serverActive = data['active'] == true;
    final serverTime = data['serverTime'];
    final parsedServerTime =
        serverTime is String ? DateTime.tryParse(serverTime) : null;
    _serverClockOffset = parsedServerTime == null
        ? Duration.zero
        : parsedServerTime.toUtc().difference(DateTime.now().toUtc());
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) async {
        try {
          await refreshViewer();
        } on Object {
          // Keep the server-synced expiry as a local fallback and retry next cycle.
        }
      },
    );
    await _registerCurrentDevice();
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
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<void> recordPlaybackEvent({
    required String eventType,
    required String sessionId,
    required String contentId,
    required String contentTitle,
    required String mediaType,
    required int positionSeconds,
    required int durationSeconds,
  }) async {
    final token = _accessToken;
    if (token == null || !_deviceAuthorized || !_serverActive) return;
    try {
      await _auth.post<Map<String, dynamic>>(
        '/functions/v1/telaviva-analytics',
        data: {
          'eventType': eventType,
          'sessionId': sessionId,
          'contentId': contentId,
          'contentTitle': contentTitle,
          'mediaType': mediaType,
          'positionSeconds': positionSeconds.clamp(0, 604800),
          'durationSeconds': durationSeconds.clamp(0, 604800),
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on Object {
      // Analytics is best-effort and must never interrupt playback.
    }
  }

  Future<Map<String, dynamic>> loadAdminAnalytics() async {
    final token = _accessToken;
    if (token == null || !isAdmin) {
      throw StateError('Acesso administrativo não autorizado.');
    }
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-analytics',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return Map<String, dynamic>.from(response.data ?? const <String, dynamic>{});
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

  Future<void> signOutLocally() async {
    await _clearSession();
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
    _serverActive = false;
    _serverClockOffset = Duration.zero;
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = null;
    _deviceHeartbeatTimer?.cancel();
    _deviceHeartbeatTimer = null;
    _deviceAuthorized = false;
    _deviceLimitReached = false;
    _currentDeviceSlot = null;
    _pendingPhone = null;
    _pendingEmail = null;
    _pendingContactPhone = null;
    _pendingContactEmail = null;
    _pendingRecoveryPhone = null;
    _passwordRecoveryPending = false;
    await _preferences.remove(_pendingEmailKey);
    await _preferences.remove(_accessKey);
    await _preferences.remove(_refreshKey);
  }

  @override
  void dispose() {
    _entitlementRefreshTimer?.cancel();
    _deviceHeartbeatTimer?.cancel();
    _auth.close();
    super.dispose();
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
      for (final key in const ['msg', 'message', 'error_description', 'error', 'details', 'hint']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) {
          final normalized = value.trim();
          final lower = normalized.toLowerCase();
          if (lower == 'invalid login credentials') {
            return 'E-mail/telefone ou senha incorretos. Confira os dados e tente novamente.';
          }
          if (lower.contains('email not confirmed')) {
            return 'Confirme o e-mail recebido antes de entrar.';
          }
          if (lower.contains('user already registered')) {
            return 'Esta conta já existe. Entre com sua senha.';
          }
          if (lower.contains('password should be at least')) {
            return 'A senha precisa ter pelo menos 8 caracteres.';
          }
          return normalized;
        }
      }
    }
    final status = error.response?.statusCode;
    if (status == 400) {
      return 'O servidor recusou os dados enviados. Confira o e-mail/telefone e a senha e tente novamente.';
    }
    if (status == 401) return 'Sua sessão expirou. Entre novamente.';
    if (status == 403) return 'Esta conta ainda não tem acesso ativo. Entre em contato com o atendimento.';
    if (status != null && status >= 500) {
      return 'O serviço de contas está temporariamente indisponível. Tente novamente em instantes.';
    }
    return 'Não foi possível concluir a solicitação. Verifique sua conexão e tente novamente.';
  }
}
).hasMatch(newPin)) {
      throw ArgumentError('O novo PIN precisa ter quatro números.');
    }
    try {
      await _auth.post<void>(
        '/functions/v1/telaviva-adult-pin',
        data: {'action': 'change', 'newPin': newPin},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map && data['error'] is String) {
        throw StateError(data['error'] as String);
      }
      rethrow;
    }
  }

  Future<void> _loadViewer() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta.');
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-status',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = response.data ?? const <String, dynamic>{};
    final user = data['user'];
    final entitlement = data['entitlement'];
    if (user is! Map || entitlement is! Map) {
      throw StateError('Não foi possível carregar a validade VIP.');
    }
    _user = Map<String, dynamic>.from(user);
    _entitlement = Map<String, dynamic>.from(entitlement);
    _serverActive = data['active'] == true;
    final serverTime = data['serverTime'];
    final parsedServerTime =
        serverTime is String ? DateTime.tryParse(serverTime) : null;
    _serverClockOffset = parsedServerTime == null
        ? Duration.zero
        : parsedServerTime.toUtc().difference(DateTime.now().toUtc());
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) async {
        try {
          await refreshViewer();
        } on Object {
          // Keep the server-synced expiry as a local fallback and retry next cycle.
        }
      },
    );
    await _registerCurrentDevice();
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
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<void> recordPlaybackEvent({
    required String eventType,
    required String sessionId,
    required String contentId,
    required String contentTitle,
    required String mediaType,
    required int positionSeconds,
    required int durationSeconds,
  }) async {
    final token = _accessToken;
    if (token == null || !_deviceAuthorized || !_serverActive) return;
    try {
      await _auth.post<Map<String, dynamic>>(
        '/functions/v1/telaviva-analytics',
        data: {
          'eventType': eventType,
          'sessionId': sessionId,
          'contentId': contentId,
          'contentTitle': contentTitle,
          'mediaType': mediaType,
          'positionSeconds': positionSeconds.clamp(0, 604800),
          'durationSeconds': durationSeconds.clamp(0, 604800),
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on Object {
      // Analytics is best-effort and must never interrupt playback.
    }
  }

  Future<Map<String, dynamic>> loadAdminAnalytics() async {
    final token = _accessToken;
    if (token == null || !isAdmin) {
      throw StateError('Acesso administrativo não autorizado.');
    }
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-analytics',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return Map<String, dynamic>.from(response.data ?? const <String, dynamic>{});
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

  Future<void> signOutLocally() async {
    await _clearSession();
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
    _serverActive = false;
    _serverClockOffset = Duration.zero;
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = null;
    _deviceHeartbeatTimer?.cancel();
    _deviceHeartbeatTimer = null;
    _deviceAuthorized = false;
    _deviceLimitReached = false;
    _currentDeviceSlot = null;
    _pendingPhone = null;
    _pendingEmail = null;
    _pendingContactPhone = null;
    _pendingContactEmail = null;
    _pendingRecoveryPhone = null;
    _passwordRecoveryPending = false;
    await _preferences.remove(_pendingEmailKey);
    await _preferences.remove(_accessKey);
    await _preferences.remove(_refreshKey);
  }

  @override
  void dispose() {
    _entitlementRefreshTimer?.cancel();
    _deviceHeartbeatTimer?.cancel();
    _auth.close();
    super.dispose();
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
      for (final key in const ['msg', 'message', 'error_description', 'error', 'details', 'hint']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) {
          final normalized = value.trim();
          final lower = normalized.toLowerCase();
          if (lower == 'invalid login credentials') {
            return 'E-mail/telefone ou senha incorretos. Confira os dados e tente novamente.';
          }
          if (lower.contains('email not confirmed')) {
            return 'Confirme o e-mail recebido antes de entrar.';
          }
          if (lower.contains('user already registered')) {
            return 'Esta conta já existe. Entre com sua senha.';
          }
          if (lower.contains('password should be at least')) {
            return 'A senha precisa ter pelo menos 8 caracteres.';
          }
          return normalized;
        }
      }
    }
    final status = error.response?.statusCode;
    if (status == 400) {
      return 'O servidor recusou os dados enviados. Confira o e-mail/telefone e a senha e tente novamente.';
    }
    if (status == 401) return 'Sua sessão expirou. Entre novamente.';
    if (status == 403) return 'Esta conta ainda não tem acesso ativo. Entre em contato com o atendimento.';
    if (status != null && status >= 500) {
      return 'O serviço de contas está temporariamente indisponível. Tente novamente em instantes.';
    }
    return 'Não foi possível concluir a solicitação. Verifique sua conexão e tente novamente.';
  }
}
).hasMatch(currentPin) ||
        !RegExp(r'^\d{4}
  Future<void> _loadViewer() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta.');
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-status',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = response.data ?? const <String, dynamic>{};
    final user = data['user'];
    final entitlement = data['entitlement'];
    if (user is! Map || entitlement is! Map) {
      throw StateError('Não foi possível carregar a validade VIP.');
    }
    _user = Map<String, dynamic>.from(user);
    _entitlement = Map<String, dynamic>.from(entitlement);
    _serverActive = data['active'] == true;
    final serverTime = data['serverTime'];
    final parsedServerTime =
        serverTime is String ? DateTime.tryParse(serverTime) : null;
    _serverClockOffset = parsedServerTime == null
        ? Duration.zero
        : parsedServerTime.toUtc().difference(DateTime.now().toUtc());
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) async {
        try {
          await refreshViewer();
        } on Object {
          // Keep the server-synced expiry as a local fallback and retry next cycle.
        }
      },
    );
    await _registerCurrentDevice();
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
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<void> recordPlaybackEvent({
    required String eventType,
    required String sessionId,
    required String contentId,
    required String contentTitle,
    required String mediaType,
    required int positionSeconds,
    required int durationSeconds,
  }) async {
    final token = _accessToken;
    if (token == null || !_deviceAuthorized || !_serverActive) return;
    try {
      await _auth.post<Map<String, dynamic>>(
        '/functions/v1/telaviva-analytics',
        data: {
          'eventType': eventType,
          'sessionId': sessionId,
          'contentId': contentId,
          'contentTitle': contentTitle,
          'mediaType': mediaType,
          'positionSeconds': positionSeconds.clamp(0, 604800),
          'durationSeconds': durationSeconds.clamp(0, 604800),
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on Object {
      // Analytics is best-effort and must never interrupt playback.
    }
  }

  Future<Map<String, dynamic>> loadAdminAnalytics() async {
    final token = _accessToken;
    if (token == null || !isAdmin) {
      throw StateError('Acesso administrativo não autorizado.');
    }
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-analytics',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return Map<String, dynamic>.from(response.data ?? const <String, dynamic>{});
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

  Future<void> signOutLocally() async {
    await _clearSession();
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
    _serverActive = false;
    _serverClockOffset = Duration.zero;
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = null;
    _deviceHeartbeatTimer?.cancel();
    _deviceHeartbeatTimer = null;
    _deviceAuthorized = false;
    _deviceLimitReached = false;
    _currentDeviceSlot = null;
    _pendingPhone = null;
    _pendingEmail = null;
    _pendingContactPhone = null;
    _pendingContactEmail = null;
    _pendingRecoveryPhone = null;
    _passwordRecoveryPending = false;
    await _preferences.remove(_pendingEmailKey);
    await _preferences.remove(_accessKey);
    await _preferences.remove(_refreshKey);
  }

  @override
  void dispose() {
    _entitlementRefreshTimer?.cancel();
    _deviceHeartbeatTimer?.cancel();
    _auth.close();
    super.dispose();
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
      for (final key in const ['msg', 'message', 'error_description', 'error', 'details', 'hint']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) {
          final normalized = value.trim();
          final lower = normalized.toLowerCase();
          if (lower == 'invalid login credentials') {
            return 'E-mail/telefone ou senha incorretos. Confira os dados e tente novamente.';
          }
          if (lower.contains('email not confirmed')) {
            return 'Confirme o e-mail recebido antes de entrar.';
          }
          if (lower.contains('user already registered')) {
            return 'Esta conta já existe. Entre com sua senha.';
          }
          if (lower.contains('password should be at least')) {
            return 'A senha precisa ter pelo menos 8 caracteres.';
          }
          return normalized;
        }
      }
    }
    final status = error.response?.statusCode;
    if (status == 400) {
      return 'O servidor recusou os dados enviados. Confira o e-mail/telefone e a senha e tente novamente.';
    }
    if (status == 401) return 'Sua sessão expirou. Entre novamente.';
    if (status == 403) return 'Esta conta ainda não tem acesso ativo. Entre em contato com o atendimento.';
    if (status != null && status >= 500) {
      return 'O serviço de contas está temporariamente indisponível. Tente novamente em instantes.';
    }
    return 'Não foi possível concluir a solicitação. Verifique sua conexão e tente novamente.';
  }
}
).hasMatch(code.trim())) {
      throw ArgumentError('Digite o código de seis números recebido por e-mail.');
    }
    try {
      final response = await _auth.post<Map<String, dynamic>>(
        '/auth/v1/verify',
        data: {'email': address, 'token': code.trim(), 'type': 'email'},
      );
      final data = response.data ?? const <String, dynamic>{};
      await _saveSession(data);
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map && data['msg'] is String) {
        throw StateError(data['msg'] as String);
      }
      throw StateError(_errorMessage(error));
    }
  }

  Future<void> changeAdultPin({required String newPin}) async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta para alterar o código.');
    if (!RegExp(r'^\\d{4}
  Future<void> _loadViewer() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta.');
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-status',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = response.data ?? const <String, dynamic>{};
    final user = data['user'];
    final entitlement = data['entitlement'];
    if (user is! Map || entitlement is! Map) {
      throw StateError('Não foi possível carregar a validade VIP.');
    }
    _user = Map<String, dynamic>.from(user);
    _entitlement = Map<String, dynamic>.from(entitlement);
    _serverActive = data['active'] == true;
    final serverTime = data['serverTime'];
    final parsedServerTime =
        serverTime is String ? DateTime.tryParse(serverTime) : null;
    _serverClockOffset = parsedServerTime == null
        ? Duration.zero
        : parsedServerTime.toUtc().difference(DateTime.now().toUtc());
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) async {
        try {
          await refreshViewer();
        } on Object {
          // Keep the server-synced expiry as a local fallback and retry next cycle.
        }
      },
    );
    await _registerCurrentDevice();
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
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<void> recordPlaybackEvent({
    required String eventType,
    required String sessionId,
    required String contentId,
    required String contentTitle,
    required String mediaType,
    required int positionSeconds,
    required int durationSeconds,
  }) async {
    final token = _accessToken;
    if (token == null || !_deviceAuthorized || !_serverActive) return;
    try {
      await _auth.post<Map<String, dynamic>>(
        '/functions/v1/telaviva-analytics',
        data: {
          'eventType': eventType,
          'sessionId': sessionId,
          'contentId': contentId,
          'contentTitle': contentTitle,
          'mediaType': mediaType,
          'positionSeconds': positionSeconds.clamp(0, 604800),
          'durationSeconds': durationSeconds.clamp(0, 604800),
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on Object {
      // Analytics is best-effort and must never interrupt playback.
    }
  }

  Future<Map<String, dynamic>> loadAdminAnalytics() async {
    final token = _accessToken;
    if (token == null || !isAdmin) {
      throw StateError('Acesso administrativo não autorizado.');
    }
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-analytics',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return Map<String, dynamic>.from(response.data ?? const <String, dynamic>{});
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

  Future<void> signOutLocally() async {
    await _clearSession();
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
    _serverActive = false;
    _serverClockOffset = Duration.zero;
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = null;
    _deviceHeartbeatTimer?.cancel();
    _deviceHeartbeatTimer = null;
    _deviceAuthorized = false;
    _deviceLimitReached = false;
    _currentDeviceSlot = null;
    _pendingPhone = null;
    _pendingEmail = null;
    _pendingContactPhone = null;
    _pendingContactEmail = null;
    _pendingRecoveryPhone = null;
    _passwordRecoveryPending = false;
    await _preferences.remove(_pendingEmailKey);
    await _preferences.remove(_accessKey);
    await _preferences.remove(_refreshKey);
  }

  @override
  void dispose() {
    _entitlementRefreshTimer?.cancel();
    _deviceHeartbeatTimer?.cancel();
    _auth.close();
    super.dispose();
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
      for (final key in const ['msg', 'message', 'error_description', 'error', 'details', 'hint']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) {
          final normalized = value.trim();
          final lower = normalized.toLowerCase();
          if (lower == 'invalid login credentials') {
            return 'E-mail/telefone ou senha incorretos. Confira os dados e tente novamente.';
          }
          if (lower.contains('email not confirmed')) {
            return 'Confirme o e-mail recebido antes de entrar.';
          }
          if (lower.contains('user already registered')) {
            return 'Esta conta já existe. Entre com sua senha.';
          }
          if (lower.contains('password should be at least')) {
            return 'A senha precisa ter pelo menos 8 caracteres.';
          }
          return normalized;
        }
      }
    }
    final status = error.response?.statusCode;
    if (status == 400) {
      return 'O servidor recusou os dados enviados. Confira o e-mail/telefone e a senha e tente novamente.';
    }
    if (status == 401) return 'Sua sessão expirou. Entre novamente.';
    if (status == 403) return 'Esta conta ainda não tem acesso ativo. Entre em contato com o atendimento.';
    if (status != null && status >= 500) {
      return 'O serviço de contas está temporariamente indisponível. Tente novamente em instantes.';
    }
    return 'Não foi possível concluir a solicitação. Verifique sua conexão e tente novamente.';
  }
}
).hasMatch(newPin)) {
      throw ArgumentError('O novo PIN precisa ter quatro números.');
    }
    try {
      await _auth.post<void>(
        '/functions/v1/telaviva-adult-pin',
        data: {'action': 'change', 'newPin': newPin},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map && data['error'] is String) {
        throw StateError(data['error'] as String);
      }
      rethrow;
    }
  }

  Future<void> _loadViewer() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta.');
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-status',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = response.data ?? const <String, dynamic>{};
    final user = data['user'];
    final entitlement = data['entitlement'];
    if (user is! Map || entitlement is! Map) {
      throw StateError('Não foi possível carregar a validade VIP.');
    }
    _user = Map<String, dynamic>.from(user);
    _entitlement = Map<String, dynamic>.from(entitlement);
    _serverActive = data['active'] == true;
    final serverTime = data['serverTime'];
    final parsedServerTime =
        serverTime is String ? DateTime.tryParse(serverTime) : null;
    _serverClockOffset = parsedServerTime == null
        ? Duration.zero
        : parsedServerTime.toUtc().difference(DateTime.now().toUtc());
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) async {
        try {
          await refreshViewer();
        } on Object {
          // Keep the server-synced expiry as a local fallback and retry next cycle.
        }
      },
    );
    await _registerCurrentDevice();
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
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<void> recordPlaybackEvent({
    required String eventType,
    required String sessionId,
    required String contentId,
    required String contentTitle,
    required String mediaType,
    required int positionSeconds,
    required int durationSeconds,
  }) async {
    final token = _accessToken;
    if (token == null || !_deviceAuthorized || !_serverActive) return;
    try {
      await _auth.post<Map<String, dynamic>>(
        '/functions/v1/telaviva-analytics',
        data: {
          'eventType': eventType,
          'sessionId': sessionId,
          'contentId': contentId,
          'contentTitle': contentTitle,
          'mediaType': mediaType,
          'positionSeconds': positionSeconds.clamp(0, 604800),
          'durationSeconds': durationSeconds.clamp(0, 604800),
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on Object {
      // Analytics is best-effort and must never interrupt playback.
    }
  }

  Future<Map<String, dynamic>> loadAdminAnalytics() async {
    final token = _accessToken;
    if (token == null || !isAdmin) {
      throw StateError('Acesso administrativo não autorizado.');
    }
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-analytics',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return Map<String, dynamic>.from(response.data ?? const <String, dynamic>{});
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

  Future<void> signOutLocally() async {
    await _clearSession();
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
    _serverActive = false;
    _serverClockOffset = Duration.zero;
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = null;
    _deviceHeartbeatTimer?.cancel();
    _deviceHeartbeatTimer = null;
    _deviceAuthorized = false;
    _deviceLimitReached = false;
    _currentDeviceSlot = null;
    _pendingPhone = null;
    _pendingEmail = null;
    _pendingContactPhone = null;
    _pendingContactEmail = null;
    _pendingRecoveryPhone = null;
    _passwordRecoveryPending = false;
    await _preferences.remove(_pendingEmailKey);
    await _preferences.remove(_accessKey);
    await _preferences.remove(_refreshKey);
  }

  @override
  void dispose() {
    _entitlementRefreshTimer?.cancel();
    _deviceHeartbeatTimer?.cancel();
    _auth.close();
    super.dispose();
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
      for (final key in const ['msg', 'message', 'error_description', 'error', 'details', 'hint']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) {
          final normalized = value.trim();
          final lower = normalized.toLowerCase();
          if (lower == 'invalid login credentials') {
            return 'E-mail/telefone ou senha incorretos. Confira os dados e tente novamente.';
          }
          if (lower.contains('email not confirmed')) {
            return 'Confirme o e-mail recebido antes de entrar.';
          }
          if (lower.contains('user already registered')) {
            return 'Esta conta já existe. Entre com sua senha.';
          }
          if (lower.contains('password should be at least')) {
            return 'A senha precisa ter pelo menos 8 caracteres.';
          }
          return normalized;
        }
      }
    }
    final status = error.response?.statusCode;
    if (status == 400) {
      return 'O servidor recusou os dados enviados. Confira o e-mail/telefone e a senha e tente novamente.';
    }
    if (status == 401) return 'Sua sessão expirou. Entre novamente.';
    if (status == 403) return 'Esta conta ainda não tem acesso ativo. Entre em contato com o atendimento.';
    if (status != null && status >= 500) {
      return 'O serviço de contas está temporariamente indisponível. Tente novamente em instantes.';
    }
    return 'Não foi possível concluir a solicitação. Verifique sua conexão e tente novamente.';
  }
}
).hasMatch(newPin)) {
      throw ArgumentError('O PIN atual e o novo PIN precisam ter quatro números.');
    }
    try {
      await _auth.post<void>(
        '/functions/v1/telaviva-adult-pin',
        data: {'action': 'change', 'pin': currentPin, 'newPin': newPin},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map && data['error'] is String) {
        throw StateError(data['error'] as String);
      }
      rethrow;
    }
  }

  Future<void> _loadViewer() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta.');
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-status',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = response.data ?? const <String, dynamic>{};
    final user = data['user'];
    final entitlement = data['entitlement'];
    if (user is! Map || entitlement is! Map) {
      throw StateError('Não foi possível carregar a validade VIP.');
    }
    _user = Map<String, dynamic>.from(user);
    _entitlement = Map<String, dynamic>.from(entitlement);
    _serverActive = data['active'] == true;
    final serverTime = data['serverTime'];
    final parsedServerTime =
        serverTime is String ? DateTime.tryParse(serverTime) : null;
    _serverClockOffset = parsedServerTime == null
        ? Duration.zero
        : parsedServerTime.toUtc().difference(DateTime.now().toUtc());
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) async {
        try {
          await refreshViewer();
        } on Object {
          // Keep the server-synced expiry as a local fallback and retry next cycle.
        }
      },
    );
    await _registerCurrentDevice();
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
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<void> recordPlaybackEvent({
    required String eventType,
    required String sessionId,
    required String contentId,
    required String contentTitle,
    required String mediaType,
    required int positionSeconds,
    required int durationSeconds,
  }) async {
    final token = _accessToken;
    if (token == null || !_deviceAuthorized || !_serverActive) return;
    try {
      await _auth.post<Map<String, dynamic>>(
        '/functions/v1/telaviva-analytics',
        data: {
          'eventType': eventType,
          'sessionId': sessionId,
          'contentId': contentId,
          'contentTitle': contentTitle,
          'mediaType': mediaType,
          'positionSeconds': positionSeconds.clamp(0, 604800),
          'durationSeconds': durationSeconds.clamp(0, 604800),
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on Object {
      // Analytics is best-effort and must never interrupt playback.
    }
  }

  Future<Map<String, dynamic>> loadAdminAnalytics() async {
    final token = _accessToken;
    if (token == null || !isAdmin) {
      throw StateError('Acesso administrativo não autorizado.');
    }
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-analytics',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return Map<String, dynamic>.from(response.data ?? const <String, dynamic>{});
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

  Future<void> signOutLocally() async {
    await _clearSession();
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
    _serverActive = false;
    _serverClockOffset = Duration.zero;
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = null;
    _deviceHeartbeatTimer?.cancel();
    _deviceHeartbeatTimer = null;
    _deviceAuthorized = false;
    _deviceLimitReached = false;
    _currentDeviceSlot = null;
    _pendingPhone = null;
    _pendingEmail = null;
    _pendingContactPhone = null;
    _pendingContactEmail = null;
    _pendingRecoveryPhone = null;
    _passwordRecoveryPending = false;
    await _preferences.remove(_pendingEmailKey);
    await _preferences.remove(_accessKey);
    await _preferences.remove(_refreshKey);
  }

  @override
  void dispose() {
    _entitlementRefreshTimer?.cancel();
    _deviceHeartbeatTimer?.cancel();
    _auth.close();
    super.dispose();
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
      for (final key in const ['msg', 'message', 'error_description', 'error', 'details', 'hint']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) {
          final normalized = value.trim();
          final lower = normalized.toLowerCase();
          if (lower == 'invalid login credentials') {
            return 'E-mail/telefone ou senha incorretos. Confira os dados e tente novamente.';
          }
          if (lower.contains('email not confirmed')) {
            return 'Confirme o e-mail recebido antes de entrar.';
          }
          if (lower.contains('user already registered')) {
            return 'Esta conta já existe. Entre com sua senha.';
          }
          if (lower.contains('password should be at least')) {
            return 'A senha precisa ter pelo menos 8 caracteres.';
          }
          return normalized;
        }
      }
    }
    final status = error.response?.statusCode;
    if (status == 400) {
      return 'O servidor recusou os dados enviados. Confira o e-mail/telefone e a senha e tente novamente.';
    }
    if (status == 401) return 'Sua sessão expirou. Entre novamente.';
    if (status == 403) return 'Esta conta ainda não tem acesso ativo. Entre em contato com o atendimento.';
    if (status != null && status >= 500) {
      return 'O serviço de contas está temporariamente indisponível. Tente novamente em instantes.';
    }
    return 'Não foi possível concluir a solicitação. Verifique sua conexão e tente novamente.';
  }
}
).hasMatch(code.trim())) {
      throw ArgumentError('Digite o código de seis números recebido por e-mail.');
    }
    try {
      final response = await _auth.post<Map<String, dynamic>>(
        '/auth/v1/verify',
        data: {'email': address, 'token': code.trim(), 'type': 'email'},
      );
      final data = response.data ?? const <String, dynamic>{};
      await _saveSession(data);
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map && data['msg'] is String) {
        throw StateError(data['msg'] as String);
      }
      throw StateError(_errorMessage(error));
    }
  }

  Future<void> changeAdultPin({required String newPin}) async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta para alterar o código.');
    if (!RegExp(r'^\\d{4}
  Future<void> _loadViewer() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta.');
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-status',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = response.data ?? const <String, dynamic>{};
    final user = data['user'];
    final entitlement = data['entitlement'];
    if (user is! Map || entitlement is! Map) {
      throw StateError('Não foi possível carregar a validade VIP.');
    }
    _user = Map<String, dynamic>.from(user);
    _entitlement = Map<String, dynamic>.from(entitlement);
    _serverActive = data['active'] == true;
    final serverTime = data['serverTime'];
    final parsedServerTime =
        serverTime is String ? DateTime.tryParse(serverTime) : null;
    _serverClockOffset = parsedServerTime == null
        ? Duration.zero
        : parsedServerTime.toUtc().difference(DateTime.now().toUtc());
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) async {
        try {
          await refreshViewer();
        } on Object {
          // Keep the server-synced expiry as a local fallback and retry next cycle.
        }
      },
    );
    await _registerCurrentDevice();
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
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<void> recordPlaybackEvent({
    required String eventType,
    required String sessionId,
    required String contentId,
    required String contentTitle,
    required String mediaType,
    required int positionSeconds,
    required int durationSeconds,
  }) async {
    final token = _accessToken;
    if (token == null || !_deviceAuthorized || !_serverActive) return;
    try {
      await _auth.post<Map<String, dynamic>>(
        '/functions/v1/telaviva-analytics',
        data: {
          'eventType': eventType,
          'sessionId': sessionId,
          'contentId': contentId,
          'contentTitle': contentTitle,
          'mediaType': mediaType,
          'positionSeconds': positionSeconds.clamp(0, 604800),
          'durationSeconds': durationSeconds.clamp(0, 604800),
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on Object {
      // Analytics is best-effort and must never interrupt playback.
    }
  }

  Future<Map<String, dynamic>> loadAdminAnalytics() async {
    final token = _accessToken;
    if (token == null || !isAdmin) {
      throw StateError('Acesso administrativo não autorizado.');
    }
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-analytics',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return Map<String, dynamic>.from(response.data ?? const <String, dynamic>{});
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

  Future<void> signOutLocally() async {
    await _clearSession();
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
    _serverActive = false;
    _serverClockOffset = Duration.zero;
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = null;
    _deviceHeartbeatTimer?.cancel();
    _deviceHeartbeatTimer = null;
    _deviceAuthorized = false;
    _deviceLimitReached = false;
    _currentDeviceSlot = null;
    _pendingPhone = null;
    _pendingEmail = null;
    _pendingContactPhone = null;
    _pendingContactEmail = null;
    _pendingRecoveryPhone = null;
    _passwordRecoveryPending = false;
    await _preferences.remove(_pendingEmailKey);
    await _preferences.remove(_accessKey);
    await _preferences.remove(_refreshKey);
  }

  @override
  void dispose() {
    _entitlementRefreshTimer?.cancel();
    _deviceHeartbeatTimer?.cancel();
    _auth.close();
    super.dispose();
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
      for (final key in const ['msg', 'message', 'error_description', 'error', 'details', 'hint']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) {
          final normalized = value.trim();
          final lower = normalized.toLowerCase();
          if (lower == 'invalid login credentials') {
            return 'E-mail/telefone ou senha incorretos. Confira os dados e tente novamente.';
          }
          if (lower.contains('email not confirmed')) {
            return 'Confirme o e-mail recebido antes de entrar.';
          }
          if (lower.contains('user already registered')) {
            return 'Esta conta já existe. Entre com sua senha.';
          }
          if (lower.contains('password should be at least')) {
            return 'A senha precisa ter pelo menos 8 caracteres.';
          }
          return normalized;
        }
      }
    }
    final status = error.response?.statusCode;
    if (status == 400) {
      return 'O servidor recusou os dados enviados. Confira o e-mail/telefone e a senha e tente novamente.';
    }
    if (status == 401) return 'Sua sessão expirou. Entre novamente.';
    if (status == 403) return 'Esta conta ainda não tem acesso ativo. Entre em contato com o atendimento.';
    if (status != null && status >= 500) {
      return 'O serviço de contas está temporariamente indisponível. Tente novamente em instantes.';
    }
    return 'Não foi possível concluir a solicitação. Verifique sua conexão e tente novamente.';
  }
}
).hasMatch(newPin)) {
      throw ArgumentError('O novo PIN precisa ter quatro números.');
    }
    try {
      await _auth.post<void>(
        '/functions/v1/telaviva-adult-pin',
        data: {'action': 'change', 'newPin': newPin},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map && data['error'] is String) {
        throw StateError(data['error'] as String);
      }
      rethrow;
    }
  }

  Future<void> _loadViewer() async {
    final token = _accessToken;
    if (token == null) throw StateError('Entre na sua conta.');
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-status',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final data = response.data ?? const <String, dynamic>{};
    final user = data['user'];
    final entitlement = data['entitlement'];
    if (user is! Map || entitlement is! Map) {
      throw StateError('Não foi possível carregar a validade VIP.');
    }
    _user = Map<String, dynamic>.from(user);
    _entitlement = Map<String, dynamic>.from(entitlement);
    _serverActive = data['active'] == true;
    final serverTime = data['serverTime'];
    final parsedServerTime =
        serverTime is String ? DateTime.tryParse(serverTime) : null;
    _serverClockOffset = parsedServerTime == null
        ? Duration.zero
        : parsedServerTime.toUtc().difference(DateTime.now().toUtc());
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) async {
        try {
          await refreshViewer();
        } on Object {
          // Keep the server-synced expiry as a local fallback and retry next cycle.
        }
      },
    );
    await _registerCurrentDevice();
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
        .whereType<Map<dynamic, dynamic>>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<void> recordPlaybackEvent({
    required String eventType,
    required String sessionId,
    required String contentId,
    required String contentTitle,
    required String mediaType,
    required int positionSeconds,
    required int durationSeconds,
  }) async {
    final token = _accessToken;
    if (token == null || !_deviceAuthorized || !_serverActive) return;
    try {
      await _auth.post<Map<String, dynamic>>(
        '/functions/v1/telaviva-analytics',
        data: {
          'eventType': eventType,
          'sessionId': sessionId,
          'contentId': contentId,
          'contentTitle': contentTitle,
          'mediaType': mediaType,
          'positionSeconds': positionSeconds.clamp(0, 604800),
          'durationSeconds': durationSeconds.clamp(0, 604800),
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on Object {
      // Analytics is best-effort and must never interrupt playback.
    }
  }

  Future<Map<String, dynamic>> loadAdminAnalytics() async {
    final token = _accessToken;
    if (token == null || !isAdmin) {
      throw StateError('Acesso administrativo não autorizado.');
    }
    final response = await _auth.get<Map<String, dynamic>>(
      '/functions/v1/telaviva-analytics',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return Map<String, dynamic>.from(response.data ?? const <String, dynamic>{});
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

  Future<void> signOutLocally() async {
    await _clearSession();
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
    _serverActive = false;
    _serverClockOffset = Duration.zero;
    _entitlementRefreshTimer?.cancel();
    _entitlementRefreshTimer = null;
    _deviceHeartbeatTimer?.cancel();
    _deviceHeartbeatTimer = null;
    _deviceAuthorized = false;
    _deviceLimitReached = false;
    _currentDeviceSlot = null;
    _pendingPhone = null;
    _pendingEmail = null;
    _pendingContactPhone = null;
    _pendingContactEmail = null;
    _pendingRecoveryPhone = null;
    _passwordRecoveryPending = false;
    await _preferences.remove(_pendingEmailKey);
    await _preferences.remove(_accessKey);
    await _preferences.remove(_refreshKey);
  }

  @override
  void dispose() {
    _entitlementRefreshTimer?.cancel();
    _deviceHeartbeatTimer?.cancel();
    _auth.close();
    super.dispose();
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
      for (final key in const ['msg', 'message', 'error_description', 'error', 'details', 'hint']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) {
          final normalized = value.trim();
          final lower = normalized.toLowerCase();
          if (lower == 'invalid login credentials') {
            return 'E-mail/telefone ou senha incorretos. Confira os dados e tente novamente.';
          }
          if (lower.contains('email not confirmed')) {
            return 'Confirme o e-mail recebido antes de entrar.';
          }
          if (lower.contains('user already registered')) {
            return 'Esta conta já existe. Entre com sua senha.';
          }
          if (lower.contains('password should be at least')) {
            return 'A senha precisa ter pelo menos 8 caracteres.';
          }
          return normalized;
        }
      }
    }
    final status = error.response?.statusCode;
    if (status == 400) {
      return 'O servidor recusou os dados enviados. Confira o e-mail/telefone e a senha e tente novamente.';
    }
    if (status == 401) return 'Sua sessão expirou. Entre novamente.';
    if (status == 403) return 'Esta conta ainda não tem acesso ativo. Entre em contato com o atendimento.';
    if (status != null && status >= 500) {
      return 'O serviço de contas está temporariamente indisponível. Tente novamente em instantes.';
    }
    return 'Não foi possível concluir a solicitação. Verifique sua conexão e tente novamente.';
  }
}
