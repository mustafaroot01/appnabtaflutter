import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api.dart';
import '../models/user.dart';
import '../utils/image_compress.dart';
import '../utils/phone.dart';

class AuthService {
  final Dio _dio = createDio();

  static const _tokenKey = 'auth_token';
  static const _userKey = 'auth_user';

  /// نحفظ آخر بيانات للمستخدم محلياً حتى يفتح التطبيق مسجّل الدخول فوراً
  /// بدل انتظار طلب `me` من الخادم في كل تشغيل.
  Future<void> _cacheUser(Map<String, dynamic>? json) async {
    if (json == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userKey, jsonEncode(json));
  }

  Future<User?> cachedUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_userKey);
      if (raw == null || prefs.getString(_tokenKey) == null) return null;
      return User.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveToken(dynamic token) async {
    if (token == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token.toString());
  }

  Future<User> login(String phone, String password) async {
    final res = await _dio.post('/citizen/auth/login', data: {
      'phone': normalizePhone(phone),
      'password': password,
    });

    final userData = res.data['user'] as Map<String, dynamic>;
    await _saveToken(res.data['token']);
    await _cacheUser(userData);
    return User.fromJson(userData);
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
    final formData = FormData.fromMap({
      'name': name,
      'phone': normalizePhone(phone),
      'password': password,
      'account_type_id': accountTypeId,
      'governorate_id': governorateId,
      'district_id': districtId,
      if (avatarBytes != null)
        'avatar': MultipartFile.fromBytes(
          await compressImage(avatarBytes, maxDimension: 512),
          filename: 'avatar.jpg',
          contentType: DioMediaType('image', 'jpeg'),
        ),
    });

    await _dio.post('/citizen/auth/register', data: formData);
  }

  Future<User> updateProfile({
    required String name,
    String? email,
    Uint8List? avatarBytes,
  }) async {
    final formData = FormData.fromMap({
      'name': name,
      if (email != null) 'email': email,
      if (avatarBytes != null)
        'avatar': MultipartFile.fromBytes(
          await compressImage(avatarBytes, maxDimension: 512),
          filename: 'avatar.jpg',
          contentType: DioMediaType('image', 'jpeg'),
        ),
    });

    final res = await _dio.post('/citizen/profile', data: formData);
    final data = res.data['data'] as Map<String, dynamic>;
    await _cacheUser(data);
    return User.fromJson(data);
  }

  Future<void> verifyOtp(String phone, String code) async {
    final res = await _dio.post('/citizen/auth/verify-otp', data: {
      'phone': normalizePhone(phone),
      'code': code,
    });
    await _saveToken(res.data['token']);
  }

  Future<void> resendOtp(String phone) async {
    await _dio.post('/citizen/auth/resend-otp', data: {'phone': normalizePhone(phone)});
  }

  Future<void> forgotPassword(String phone) async {
    await _dio.post('/citizen/auth/forgot-password', data: {'phone': normalizePhone(phone)});
  }

  Future<User> resetPassword(String phone, String code, String password) async {
    final res = await _dio.post('/citizen/auth/reset-password', data: {
      'phone': normalizePhone(phone),
      'code': code,
      'password': password,
      'password_confirmation': password,
    });
    await _saveToken(res.data['token']);
    final data = res.data['user'] as Map<String, dynamic>;
    await _cacheUser(data);
    return User.fromJson(data);
  }

  Future<User?> me() async {
    try {
      final res = await _dio.get('/citizen/auth/me');
      final data = res.data['data'] as Map<String, dynamic>;
      await _cacheUser(data);
      return User.fromJson(data);
    } catch (_) {
      return null;
    }
  }

  Future<void> logout() async {
    try {
      await _dio.post('/citizen/auth/logout');
    } catch (_) {
      // التوكن ممكن يكون انحذف من السيرفر (حظر/طلب حذف) — نكمل تسجيل الخروج محلياً
    } finally {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
      await prefs.remove(_userKey);
    }
  }

  Future<bool> hasToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey) != null;
  }

  /// رسالة الخادم الحقيقية من خطأ dio (مثل "الحساب غير مفعّل") إن وُجدت.
  static String? serverMessage(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map) {
        final errors = data['errors'];
        if (errors is Map && errors.isNotEmpty) {
          final first = errors.values.first;
          if (first is List && first.isNotEmpty) return first.first.toString();
        }
        if (data['message'] != null) return data['message'].toString();
      }
    }
    return null;
  }
}
