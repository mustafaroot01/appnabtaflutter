import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/api.dart';
import '../models/user.dart';
import '../services/app_cache.dart';
import '../services/auth_service.dart';

class AuthState {
  final User? user;
  final bool isLoading;

  AuthState({this.user, this.isLoading = false});

  bool get isLoggedIn => user != null;

  AuthState copyWith({User? user, bool? isLoading, bool clearUser = false}) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  final AuthService _service = AuthService();

  @override
  AuthState build() {
    accountBlockedSignal.addListener(_onAccountBlocked);
    ref.onDispose(() => accountBlockedSignal.removeListener(_onAccountBlocked));
    _init();
    return AuthState();
  }

  Future<void> _init() async {
    final hasToken = await _service.hasToken();
    if (!hasToken) return;

    // ١) نعرض المستخدم المحفوظ محلياً فوراً (بدون انتظار الشبكة).
    final cached = await _service.cachedUser();
    if (cached != null) {
      state = AuthState(user: cached);
    } else {
      state = state.copyWith(isLoading: true);
    }

    // ٢) نحدّث البيانات من الخادم بالخلفية.
    final user = await _service.me();
    if (user != null) {
      state = AuthState(user: user);
    } else if (!await _service.hasToken()) {
      // التوكن انتهى (401) — نخرج المستخدم.
      state = AuthState();
    } else {
      // فشل شبكة مؤقت: نبقي البيانات المحفوظة إن وُجدت.
      state = AuthState(user: cached);
    }
  }

  Future<void> login(String phone, String password) async {
    state = state.copyWith(isLoading: true);
    try {
      final user = await _service.login(phone, password);
      state = AuthState(user: user);
    } catch (e) {
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }

  Future<void> register({
    required String name,
    required String phone,
    required String password,
    required int accountTypeId,
    required int governorateId,
    required int districtId,
    Uint8List? avatarBytes,
  }) async {
    state = state.copyWith(isLoading: true);
    try {
      await _service.register(
        name: name,
        phone: phone,
        password: password,
        accountTypeId: accountTypeId,
        governorateId: governorateId,
        districtId: districtId,
        avatarBytes: avatarBytes,
      );
      state = state.copyWith(isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }

  Future<void> updateProfile({
    required String name,
    String? email,
    Uint8List? avatarBytes,
  }) async {
    final user = await _service.updateProfile(
      name: name,
      email: email,
      avatarBytes: avatarBytes,
    );
    state = AuthState(user: user);
  }

  Future<void> verifyOtp(String phone, String otp) async {
    state = state.copyWith(isLoading: true);
    try {
      await _service.verifyOtp(phone, otp);
      final user = await _service.me();
      state = AuthState(user: user);
    } catch (e) {
      state = state.copyWith(isLoading: false);
      rethrow;
    }
  }

  Future<void> forgotPassword(String phone) => _service.forgotPassword(phone);

  Future<void> resetPassword(String phone, String code, String password) async {
    final user = await _service.resetPassword(phone, code, password);
    state = AuthState(user: user);
  }

  Future<void> logout() async {
    await _service.logout();
    AppCache.instance.clearUserSpecific();
    state = AuthState();
  }

  void refresh() => _init();

  /// حظر من الإدارة: التوكن حُذف مسبقاً — نمسح بيانات المستخدم ونخرجه.
  void _onAccountBlocked() {
    if (accountBlockedSignal.value == null || state.user == null) return;
    AppCache.instance.clearUserSpecific();
    state = AuthState();
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);
