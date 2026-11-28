import '../config/api.dart';

/// قسم محتوى (عنوان + نص).
typedef ContentSection = (String title, String body);

class ContentService {
  final _dio = createDio();

  /// جلب محتوى حسب المفتاح (privacy_policy | about).
  /// يُرجع (title, sections) أو null عند الفشل (ليستخدم المستدعي القيم الافتراضية).
  Future<(String, List<ContentSection>)?> fetch(String key) async {
    try {
      final res = await _dio.get('/contents/$key');
      final data = res.data['data'];
      if (data == null) return null;
      final title = (data['title'] ?? '') as String;
      final sections = ((data['sections'] as List?) ?? [])
          .map<ContentSection>((e) => ((e['title'] ?? '') as String, (e['body'] ?? '') as String))
          .toList();
      return (title, sections);
    } catch (_) {
      return null;
    }
  }
}
