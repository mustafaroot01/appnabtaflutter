import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config/api.dart';
import 'disk_cache.dart';

/// منشور في المدونة.
class Post {
  final int id;
  final String title;
  final String? body;
  final String? image;
  final String? linkUrl;
  final String? linkLabel;
  final DateTime? publishedAt;

  const Post({
    required this.id,
    required this.title,
    this.body,
    this.image,
    this.linkUrl,
    this.linkLabel,
    this.publishedAt,
  });

  factory Post.fromJson(Map<String, dynamic> j) => Post(
        id: (j['id'] as num).toInt(),
        title: (j['title'] ?? '').toString(),
        body: j['body'] as String?,
        image: j['image'] as String?,
        linkUrl: j['link_url'] as String?,
        linkLabel: j['link_label'] as String?,
        publishedAt: DateTime.tryParse((j['published_at'] ?? '').toString())?.toLocal(),
      );
}

/// روابط التواصل + معلومات قفل التحديث (من لوحة التحكم).
class AppConfig {
  final Map<String, String> social; // instagram/facebook/whatsapp/tiktok → رابط
  final bool forceUpdate;
  final String? minVersionAndroid;
  final String? minVersionIos;
  final String? updateMessage;
  final String? androidUrl;
  final String? iosUrl;

  const AppConfig({
    this.social = const {},
    this.forceUpdate = false,
    this.minVersionAndroid,
    this.minVersionIos,
    this.updateMessage,
    this.androidUrl,
    this.iosUrl,
  });

  factory AppConfig.fromJson(Map<String, dynamic> j) {
    final s = (j['social'] as Map?) ?? {};
    final u = (j['update'] as Map?) ?? {};
    final social = <String, String>{};
    for (final k in ['instagram', 'facebook', 'whatsapp', 'tiktok']) {
      final v = (s[k] ?? '').toString().trim();
      if (v.isNotEmpty) social[k] = v;
    }
    return AppConfig(
      social: social,
      forceUpdate: u['force'] == true,
      minVersionAndroid: (u['min_version_android'] as String?)?.trim(),
      minVersionIos: (u['min_version_ios'] as String?)?.trim(),
      updateMessage: u['message'] as String?,
      androidUrl: u['android_url'] as String?,
      iosUrl: u['ios_url'] as String?,
    );
  }

  /// رابط المتجر المناسب للمنصة الحالية.
  String? get storeUrl => _isIos ? iosUrl : androidUrl;

  bool get _isIos => defaultTargetPlatform == TargetPlatform.iOS;

  /// أقل نسخة مسموحة لمنصة الجهاز الحالي (فارغ = لا قفل عليها).
  String? get minVersion {
    final v = _isIos ? minVersionIos : minVersionAndroid;
    return (v == null || v.isEmpty) ? null : v;
  }

  /// هل النسخة [current] أقدم من أقل نسخة مسموحة لمنصتها والقفل مفعّل؟
  bool blocks(String current) {
    final min = minVersion;
    if (!forceUpdate || min == null) return false;
    return compareVersions(current, min) < 0;
  }
}

/// يقارن "1.2.0" مع "1.10" رقماً رقماً (المفقود = 0).
int compareVersions(String a, String b) {
  List<int> parts(String v) =>
      v.split('+').first.split('.').map((p) => int.tryParse(p.trim()) ?? 0).toList();
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}

class AppConfigService {
  AppConfigService._();
  static final instance = AppConfigService._();

  final _dio = createDio();
  AppConfig? _config;
  List<Post>? _posts;

  AppConfig? get cached => _config;
  List<Post>? get cachedPosts =>
      _posts ??= DiskCache.posts?.map(Post.fromJson).toList();

  Future<AppConfig?> config({bool forceRefresh = false, Duration? timeout}) async {
    if (!forceRefresh && _config != null) return _config;
    try {
      var req = _dio.get('/app-config');
      if (timeout != null) req = req.timeout(timeout);
      final res = await req;
      _config = AppConfig.fromJson(Map<String, dynamic>.from(res.data as Map));
    } catch (_) {
      // بدون اتصال: نكمل بآخر إعدادات معروفة (أو بدونها)
    }
    return _config;
  }

  /// صفحة من منشورات المدونة.
  Future<({List<Post> posts, bool hasMore})> posts({int page = 1}) async {
    final res = await _dio.get('/posts', queryParameters: {'page': page, 'per_page': 15});
    final list = ((res.data['data'] as List?) ?? [])
        .map((e) => Post.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    if (page == 1) {
      _posts = list;
      DiskCache.savePosts((res.data['data'] as List?) ?? []);
    }
    return (posts: list, hasMore: res.data['has_more'] == true);
  }

  Future<Post> post(int id) async {
    final res = await _dio.get('/posts/$id');
    return Post.fromJson(Map<String, dynamic>.from(res.data['data'] as Map));
  }
}

/// يفتح رابطاً خارج التطبيق (المتصفح أو تطبيق الموقع نفسه).
/// يقبل رقم واتساب مجرّداً ويحوّله إلى wa.me.
Future<bool> openExternal(String raw) async {
  var url = raw.trim();
  if (url.isEmpty) return false;
  final digits = url.replaceAll(RegExp(r'[^\d]'), '');
  if (!url.contains('/') && !url.contains('.') && digits.length >= 8) {
    url = 'https://wa.me/$digits';
  } else if (!url.startsWith(RegExp(r'https?://'))) {
    url = 'https://$url';
  }
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
