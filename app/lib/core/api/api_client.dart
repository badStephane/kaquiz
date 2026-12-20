import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;

import 'api_exception.dart';

/// The one HTTP client for `swagger.yml`: it builds the URLs, adds the token
/// header and turns failures into [ApiException].
class ApiClient {
  ApiClient({
    required Uri baseUrl,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
  })  : _apiRoot = _trimTrailingSlash(baseUrl.toString()),
        _http = httpClient ?? http.Client();

  static const _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  final String _apiRoot;
  final http.Client _http;
  final Duration timeout;

  /// POSTs [body] as JSON to `/api<path>` and returns the decoded object.
  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, Object?> body, {
    String? accessToken,
  }) async {
    final response = await _send(() => _http.post(
          Uri.parse('$_apiRoot/api$path'),
          headers: _headers(accessToken),
          body: jsonEncode(body),
        ));
    return _decodeObject(response);
  }

  Map<String, String> _headers(String? accessToken) => {
        ..._jsonHeaders,
        if (accessToken != null) 'Authorization': 'Bearer $accessToken',
      };

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(timeout);
    } on SocketException {
      throw const ApiException.network();
    } on http.ClientException {
      throw const ApiException.network();
    } on TimeoutException {
      throw const ApiException.network('timeout');
    }
  }

  static Map<String, dynamic> _decodeObject(http.Response response) {
    final status = response.statusCode;
    final decoded = _tryDecode(response.body);
    if (status < 200 || status >= 300) {
      final error = decoded is Map<String, dynamic> ? decoded['error'] : null;
      throw ApiException(
        statusCode: status,
        message: error is String && error.isNotEmpty ? error : 'HTTP $status',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw ApiException(statusCode: status, message: 'unexpected response body');
    }
    return decoded;
  }

  static Object? _tryDecode(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  static String _trimTrailingSlash(String url) =>
      url.endsWith('/') ? url.substring(0, url.length - 1) : url;
}
