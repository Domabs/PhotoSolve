import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/question_category.dart';
import '../models/saved_question.dart';
import 'api_config.dart';

class QuestionService {
  static const _timeout = Duration(seconds: 30);

  Future<List<QuestionCategory>> getCategories() async {
    final data = await _getJson(ApiConfig.endpoint('categories'));
    return (data['categories'] as List<dynamic>)
        .map((item) => QuestionCategory.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<QuestionCategory> createCategory(String name) async {
    final data = await _sendJson(http.post, ApiConfig.endpoint('categories'), {
      'name': name,
    });
    return QuestionCategory.fromJson(data['category'] as Map<String, dynamic>);
  }

  Future<void> reorderCategories(List<int> categoryIds) async {
    await _sendJson(
      (uri, {headers, body}) => http.put(uri, headers: headers, body: body),
      ApiConfig.endpoint('categories/order'),
      {'ids': categoryIds},
    );
  }

  Future<QuestionCategory> updateCategory(int id, String name) async {
    final data = await _sendJson(
      (uri, {headers, body}) => http.patch(uri, headers: headers, body: body),
      ApiConfig.endpoint('categories/$id'),
      {'name': name},
    );
    return QuestionCategory.fromJson(data['category'] as Map<String, dynamic>);
  }

  Future<void> deleteCategory(int id) async {
    await _sendJson(http.delete, ApiConfig.endpoint('categories/$id'), null);
  }

  Future<List<SavedQuestion>> getQuestions({int? categoryId}) async {
    final uri = ApiConfig.endpoint('questions').replace(
      queryParameters: categoryId == null
          ? null
          : {'categoryId': '$categoryId'},
    );
    final data = await _getJson(uri);
    return (data['questions'] as List<dynamic>)
        .map((item) => SavedQuestion.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<SavedQuestion> getQuestion(int id) async {
    final data = await _getJson(ApiConfig.endpoint('questions/$id'));
    return SavedQuestion.fromJson(data['question'] as Map<String, dynamic>);
  }

  Future<SavedQuestion> createQuestion({
    required String imagePath,
    required String mimeType,
    required String explanation,
    required String keywords,
    required int categoryId,
  }) async {
    final bytes = await File(imagePath).readAsBytes();
    final data = await _sendJson(
      http.post,
      ApiConfig.endpoint('questions'),
      {
        'image': base64Encode(bytes),
        'mimeType': mimeType,
        'explanation': explanation,
        'keywords': keywords.trim(),
        'categoryId': categoryId,
      },
      timeout: const Duration(seconds: 60),
    );
    return SavedQuestion.fromJson(data['question'] as Map<String, dynamic>);
  }

  Future<SavedQuestion> updateQuestion({
    required int id,
    required int? categoryId,
    required String explanation,
    required String keywords,
  }) async {
    final data = await _sendJson(
      (uri, {headers, body}) => http.patch(uri, headers: headers, body: body),
      ApiConfig.endpoint('questions/$id'),
      {
        'categoryId': categoryId,
        'explanation': explanation,
        'keywords': keywords.trim(),
      },
    );
    return SavedQuestion.fromJson(data['question'] as Map<String, dynamic>);
  }

  Future<void> deleteQuestion(int id) async {
    await _sendJson(http.delete, ApiConfig.endpoint('questions/$id'), null);
  }

  Uri imageUri(String imagePath) => ApiConfig.endpoint(imagePath);

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    if (!ApiConfig.isAllowed) throw Exception('API 서버 주소를 확인해 주세요.');
    final response = await http.get(uri).timeout(_timeout);
    return _decode(response);
  }

  Future<Map<String, dynamic>> _sendJson(
    Future<http.Response> Function(
      Uri, {
      Map<String, String>? headers,
      Object? body,
    })
    send,
    Uri uri,
    Object? body, {
    Duration timeout = _timeout,
  }) async {
    if (!ApiConfig.isAllowed) throw Exception('API 서버 주소를 확인해 주세요.');
    final response = await send(
      uri,
      headers: body == null ? null : {'Content-Type': 'application/json'},
      body: body == null ? null : jsonEncode(body),
    ).timeout(timeout);
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map<String, dynamic>) throw Exception('서버 응답을 읽을 수 없어요.');
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(data['error'] as String? ?? '서버 요청에 실패했어요.');
    }
    return data;
  }
}
