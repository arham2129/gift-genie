import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'offline.dart';

class CampusApi {
  static const configured = String.fromEnvironment(
    'GIFT_API_URL',
    defaultValue: kIsWeb ? '/api' : '',
  );
  String base = configured;
  final offline = ValueNotifier<bool>(demo || configured.isEmpty);
  bool get localOnly => demo || base.isEmpty;
  bool get local => localOnly || offline.value;
  void setServer(String url) {
    base = url;
    offline.value = localOnly;
  }

  Future<dynamic> request(
    String path, [
    Map<String, dynamic>? payload,
    String token = '',
  ]) async {
    final public =
        path == '/ask' ||
        path == '/places' ||
        path.startsWith('/documents') ||
        path.startsWith('/search?');
    if (localOnly ||
        path.startsWith('/documents/sample-') ||
        payload?['document']?.toString().startsWith('sample-') == true) {
      return localRequest(path, payload);
    }
    final uri = Uri.parse('$base$path');
    final headers = {
      'Content-Type': 'application/json',
      if (!public && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
    try {
      final r = await (payload == null
              ? http.get(uri, headers: headers)
              : http.post(uri, headers: headers, body: jsonEncode(payload)))
          .timeout(Duration(seconds: public ? 4 : 10));
      if (r.statusCode >= 500)
        throw http.ClientException('Service unavailable');
      offline.value = false;
      if (r.statusCode == 401)
        throw FormatException(
          path == '/account/login'
              ? 'Check username and password.'
              : 'Session expired. Sign out and sign in again.',
        );
      if (r.statusCode != 200) {
        final detail = jsonDecode(utf8.decode(r.bodyBytes))['detail'];
        throw FormatException(
          detail is String ? detail : 'Check the information and try again.',
        );
      }
      return jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      rethrow;
    } catch (_) {
      offline.value = true;
      if (public && !path.startsWith('/documents/'))
        return localRequest(path, payload);
      rethrow;
    }
  }
}
