import '../config/api.dart';

class AccountService {
  final _dio = createDio();

  /// حالة طلب الحذف الحالي: (hasPending, requestedAt).
  Future<(bool, String?)> deletionStatus() async {
    try {
      final res = await _dio.get('/citizen/account/deletion-request');
      return ((res.data['has_pending'] ?? false) as bool, res.data['requested_at'] as String?);
    } catch (_) {
      return (false, null);
    }
  }

  /// إرسال طلب حذف الحساب (يتطلب كلمة المرور). يُرجع رسالة الخادم.
  Future<String> requestDeletion({required String password, String? reason}) async {
    final res = await _dio.post('/citizen/account/deletion-request', data: {
      'password': password,
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    });
    return (res.data['message'] ?? '') as String;
  }

  /// إلغاء طلب الحذف المعلّق.
  Future<void> cancelDeletion() async {
    await _dio.delete('/citizen/account/deletion-request');
  }
}
