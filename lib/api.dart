import 'dart:convert';
import 'package:http/http.dart' as http;

class CampusApi {
  final String base;
  const CampusApi(this.base);
  Future<dynamic> request(String path, [String? question]) async {
    final uri = Uri.parse('$base$path');
    final response = await (question == null
            ? http.get(uri)
            : http.post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'question': question}),
            ))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) throw StateError('Service unavailable');
    return jsonDecode(utf8.decode(response.bodyBytes));
  }
}
