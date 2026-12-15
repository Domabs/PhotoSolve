import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'api_config.dart';

class SolveService {
  static const _maxImageBytes = 7 * 1024 * 1024;
  static const _supportedImageTypes = {
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/gif',
  };

  Future<String> solveImage({
    required String imagePath,
    required String mimeType,
    String prompt = '',
  }) async {
    if (!ApiConfig.isAllowed) throw Exception('풀이 서버 주소를 확인해 주세요.');

    final normalizedMimeType = mimeType.toLowerCase();
    if (!_supportedImageTypes.contains(normalizedMimeType)) {
      throw Exception('JPG 또는 PNG 사진을 선택해 주세요.');
    }

    final file = File(imagePath);
    final imageSize = await file.length();
    if (imageSize > _maxImageBytes) {
      throw Exception('사진 용량이 커요. 다른 사진을 선택해 주세요.');
    }

    final response = await http
        .post(
          ApiConfig.solveUri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'image': base64Encode(await file.readAsBytes()),
            'mimeType': normalizedMimeType,
            'prompt': prompt.trim(),
          }),
        )
        .timeout(const Duration(seconds: 70));

    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map<String, dynamic>) throw Exception('서버 응답을 읽을 수 없어요.');
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(data['error'] as String? ?? '풀이 서버에 연결하지 못했어요.');
    }
    if (data['solution'] is! String ||
        (data['solution'] as String).trim().isEmpty) {
      throw Exception('풀이 서버 응답을 확인할 수 없어요.');
    }
    return data['solution'] as String;
  }
}
