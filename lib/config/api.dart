import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

// لتجاوز الرابط محلياً أثناء التطوير استخدم: --dart-define=API_BASE_URL=http://10.0.2.2:8000/api
const String baseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'https://diyala.org/api');

/// تُطلق عندما تحظر الإدارة حساب المستخدم أثناء جلسته (403 + code=account_blocked).
/// القيمة = رسالة الخادم. يستمع لها AuthNotifier (تسجيل خروج) و AccountBlockedListener (التنبيه).
final ValueNotifier<String?> accountBlockedSignal = ValueNotifier<String?>(null);

Dio createDio() {
  final dio = Dio(BaseOptions(
    baseUrl: baseUrl,
    connectTimeout: const Duration(seconds: 15),
    sendTimeout: const Duration(seconds: 60),
    receiveTimeout: const Duration(seconds: 30),
    // ملاحظة: لا نضبط Content-Type هنا عمداً — dio يحدده تلقائياً:
    // application/json للخرائط، و multipart/form-data (مع boundary) للـ FormData.
    // ضبطه ثابتاً كان يكسر رفع الصور ويسبب 422.
    headers: {
      'Accept': 'application/json',
    },
  ));

  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) async {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      if (token != null) {
        options.headers['Authorization'] = 'Bearer $token';
      }
      handler.next(options);
    },
    onError: (error, handler) {
      final data = error.response?.data;
      final hadToken = error.requestOptions.headers['Authorization'] != null;
      if (hadToken &&
          error.response?.statusCode == 403 &&
          data is Map &&
          data['code'] == 'account_blocked') {
        // الحساب محظور من الإدارة: الخادم حذف التوكن — نحذفه محلياً ونبلّغ التطبيق
        SharedPreferences.getInstance().then((p) async {
          await p.remove('auth_token');
          await p.remove('auth_user');
          accountBlockedSignal.value = (data['message'] ?? '').toString();
        });
      } else if (error.response?.statusCode == 401) {
        // token expired — clear and redirect to login
        SharedPreferences.getInstance().then((p) => p.remove('auth_token'));
      }
      handler.next(error);
    },
  ));

  return dio;
}
