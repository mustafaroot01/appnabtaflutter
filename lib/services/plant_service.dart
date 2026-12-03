import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../config/api.dart';
import '../models/plant.dart';
import '../utils/image_compress.dart';
import 'app_cache.dart';
import 'disk_cache.dart';

class PlantService {
  final Dio _dio = createDio();

  Future<List<Plant>> myPlants({
    int page = 1,
    int perPage = 15,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && page == 1 && AppCache.instance.myPlants != null) {
      return AppCache.instance.myPlants!;
    }
    final res = await _dio.get('/citizen/my-plants', queryParameters: {
      'page': page,
      'per_page': perPage,
    });
    final list = res.data['data'] as List;
    final plants = list.map((j) => Plant.fromJson(j)).toList();
    if (page == 1) {
      AppCache.instance.setMyPlants(plants);
      DiskCache.saveMyPlants(list);
    }
    return plants;
  }

  Future<Plant> show(int id) async {
    final res = await _dio.get('/citizen/plants/$id');
    return Plant.fromJson(res.data['data']);
  }

  Future<Plant> store({
    required int categoryId,
    required String name,
    required double latitude,
    required double longitude,
    String? type,
    String? plantingDate,
    String? description,
    int? governorateId,
    int? districtId,
    int? campaignId,
    Uint8List? imageBytes,
    Uint8List? preCompressedBytes,
    String? imageFileName,
  }) async {
    final uploadBytes = preCompressedBytes ??
        (imageBytes != null ? await compressImage(imageBytes) : null);

    final formData = FormData.fromMap({
      'category_id': categoryId,
      'name': name,
      'latitude': latitude,
      'longitude': longitude,
      if (type != null) 'type': type,
      if (plantingDate != null) 'planting_date': plantingDate,
      if (description != null) 'description': description,
      if (governorateId != null) 'governorate_id': governorateId,
      if (districtId != null) 'district_id': districtId,
      if (campaignId != null) 'campaign_id': campaignId,
      if (uploadBytes != null)
        'image': MultipartFile.fromBytes(
          uploadBytes,
          filename: 'plant.jpg',
          contentType: DioMediaType('image', 'jpeg'),
        ),
    });

    final res = await _dio.post('/citizen/plants', data: formData);
    final plant = Plant.fromJson(res.data['data']);
    AppCache.instance.prependMyPlant(plant);
    return plant;
  }

  Future<Plant> update(int id, Map<String, dynamic> data) async {
    final res = await _dio.put('/citizen/plants/$id', data: data);
    return Plant.fromJson(res.data['data']);
  }

  Future<void> delete(int id) async {
    await _dio.delete('/citizen/plants/$id');
    AppCache.instance.removeMyPlant(id);
  }

  Future<void> report(
    int plantId,
    String reason, {
    String? reasonNote,
    Uint8List? imageBytes,
    Uint8List? preCompressedBytes,
    String? imageFileName,
  }) async {
    final uploadBytes = preCompressedBytes ??
        (imageBytes != null ? await compressImage(imageBytes) : null);
    final formData = FormData.fromMap({
      'reason': reason,
      if (reasonNote != null) 'reason_note': reasonNote,
      if (uploadBytes != null)
        'image': MultipartFile.fromBytes(
          uploadBytes,
          filename: 'report.jpg',
          contentType: DioMediaType('image', 'jpeg'),
        ),
    });
    await _dio.post('/citizen/plants/$plantId/report', data: formData);
    AppCache.instance.incrementPlantReport(plantId);
  }

  Future<void> water(int plantId) async {
    await _dio.post('/citizen/plants/$plantId/water');
  }

  /// إعجاب/إلغاء إعجاب — يُرجع (liked, likesCount).
  Future<(bool, int)> toggleLike(int plantId) async {
    final res = await _dio.post('/citizen/plants/$plantId/like');
    return (
      (res.data['liked'] ?? false) as bool,
      (res.data['likes_count'] ?? 0) as int,
    );
  }

  Future<List<Map<String, dynamic>>> categories({bool forceRefresh = false}) async {
    if (!forceRefresh && AppCache.instance.categories != null) {
      return AppCache.instance.categories!;
    }
    final res = await _dio.get('/plant-categories/active');
    final list = List<Map<String, dynamic>>.from(res.data);
    AppCache.instance.categories = list;
    return list;
  }
}
