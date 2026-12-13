import 'dart:convert';

import '../models/model_option.dart';
import 'api_service.dart';

class ModelCatalogService {
  Future<ModelCatalog> fetchModels() async {
    final response = await ApiConfig.get(
      Uri.parse('${await ApiConfig.resolveBaseUrl()}/models'),
      headers: const {
        'Content-Type': 'application/json',
        'X-API-KEY': ApiConfig.apiKey,
      },
    ).timeout(const Duration(seconds: 15));
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode != 200 || decoded is! Map<String, dynamic>) {
      throw Exception('No fue posible obtener los modelos disponibles');
    }
    return ModelCatalog.fromJson(decoded);
  }
}
