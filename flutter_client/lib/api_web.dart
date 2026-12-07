import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/browser_client.dart';
import 'package:web/web.dart' as web;

typedef RowData = Map<String, dynamic>;
RowData objectOf(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
List<RowData> rowsOf(dynamic value) {
  final rows = value is List ? value : objectOf(value)['data'];
  return rows is List
      ? rows.whereType<Map>().map((v) => Map<String, dynamic>.from(v)).toList()
      : [];
}

RowData resourceOf(dynamic value) {
  final obj = objectOf(value);
  return obj['data'] is Map ? objectOf(obj['data']) : obj;
}

class ApiException implements Exception {
  final int status;
  final String message;
  const ApiException(this.status, this.message);
  @override
  String toString() => status == 0 ? message : 'HTTP $status: $message';
}

class HotelApi {
  final Uri server;
  final Uri webOrigin;
  final BrowserClient _http = BrowserClient()..withCredentials = true;

  HotelApi(String address, String origin)
      : server = _origin(address),
        webOrigin = Uri.parse(Uri.base.origin) {
    // Browser cookies are scoped to hosts, not ports. Never send the CSRF
    // token or credentials to another hostname or to an insecure remote host.
    if (server.host != webOrigin.host ||
        server.scheme != webOrigin.scheme ||
        _origin(origin) != webOrigin) {
      _http.close();
      throw const FormatException(
          'Откройте Flutter на localhost:5173 и используйте сервер localhost:8080. Адреса должны совпадать по схеме и имени узла.');
    }
  }

  static Uri _origin(String value) {
    final uri = Uri.parse(value.trim());
    if (!['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const FormatException('Укажите адрес сервера без пути.');
    }
    if (uri.scheme == 'http' &&
        !['localhost', '127.0.0.1', '::1'].contains(uri.host)) {
      throw const FormatException('HTTP допустим только на локальном стенде.');
    }
    return Uri.parse(uri.origin);
  }

  String? _csrfToken() {
    for (final part in web.document.cookie.split(';')) {
      final cookie = part.trim();
      if (cookie.startsWith('XSRF-TOKEN=')) {
        return Uri.decodeComponent(cookie.substring('XSRF-TOKEN='.length));
      }
    }
    return null;
  }

  Future<dynamic> _request(String method, String path,
      {RowData? query,
      RowData? body,
      Map<String, String> headers = const {}}) async {
    if (!path.startsWith('/') || path.startsWith('//'))
      throw ArgumentError('Invalid API path');
    final uri = server.replace(
        path: path,
        queryParameters: query?.map((k, v) => MapEntry(k, v.toString())));
    try {
      final req = http.Request(method, uri)..followRedirects = false;
      req.headers['Accept'] = 'application/json';
      if (!['GET', 'HEAD', 'OPTIONS'].contains(method)) {
        final token = _csrfToken();
        if (token == null || token.isEmpty) {
          throw const ApiException(419,
              'CSRF cookie отсутствует. Войдите заново и проверьте localhost и настройки cookie.');
        }
        req.headers['X-XSRF-TOKEN'] = token;
      }
      req.headers.addAll(headers);
      if (body != null) {
        req.headers['Content-Type'] = 'application/json';
        req.body = jsonEncode(body);
      }
      // Origin, Referer and Cookie are set by the browser, not Dart.
      final response = await (() async {
        final streamed = await _http.send(req);
        return http.Response.fromStream(streamed);
      })()
          .timeout(const Duration(seconds: 35));
      final raw = utf8.decode(response.bodyBytes);
      dynamic data;
      if (raw.isNotEmpty) {
        try {
          data = jsonDecode(raw);
        } on FormatException {
          data = null;
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final obj = objectOf(data);
        final errors = objectOf(obj['errors'])
            .values
            .expand((v) => v is List ? v : [v])
            .map((v) => v.toString())
            .join('\n');
        final msg = response.statusCode == 419
            ? 'Сессия или CSRF устарели. Войдите заново.'
            : response.statusCode == 401
                ? 'Необходима авторизация. Проверьте данные или войдите заново.'
                : response.statusCode == 403
                    ? 'Недостаточно прав для операции.'
                    : errors.isNotEmpty
                        ? errors
                        : (obj['message']?.toString() ??
                            'Запрос отклонён сервером.');
        throw ApiException(response.statusCode, msg);
      }
      if (raw.isNotEmpty && data == null)
        throw const ApiException(
            0, 'Сервер вернул не JSON. Проверьте адрес API.');
      return data;
    } on TimeoutException {
      throw const ApiException(0,
          'Сервер не ответил вовремя. Перед повтором записи проверьте её результат.');
    } on http.ClientException {
      throw const ApiException(0,
          'Ошибка соединения или CORS. Проверьте Docker, localhost:8080 и разрешение http://localhost:5173.');
    }
  }

  Future<dynamic> get(String path, [RowData? query]) =>
      _request('GET', '/api/v1/$path', query: query);
  Future<dynamic> post(String path,
          [RowData body = const {}, Map<String, String> headers = const {}]) =>
      _request('POST', '/api/v1/$path', body: body, headers: headers);
  Future<dynamic> put(String path, RowData body) =>
      _request('PUT', '/api/v1/$path', body: body);
  Future<dynamic> patch(String path, RowData body) =>
      _request('PATCH', '/api/v1/$path', body: body);
  Future<dynamic> delete(String path) => _request('DELETE', '/api/v1/$path');
  Future<void> csrf() async {
    await _request('GET', '/sanctum/csrf-cookie');
  }

  Future<RowData> login(String email, String password) async {
    await csrf();
    return resourceOf(
        await post('login', {'email': email, 'password': password}));
  }

  Future<RowData> register(RowData body) async {
    await csrf();
    return resourceOf(await post('register', body));
  }

  Future<void> logout() async {
    await post('logout');
  }

  Future<List<RowData>> all(String path, [RowData query = const {}]) async {
    final result = <RowData>[];
    for (var page = 1; page <= 1000; page++) {
      final response = await get(path, {...query, 'page': page});
      result.addAll(rowsOf(response));
      final obj = objectOf(response);
      final last = int.tryParse(
              '${objectOf(obj['meta'])['last_page'] ?? obj['last_page'] ?? 1}') ??
          1;
      if (page >= last) return result;
    }
    throw const ApiException(0, 'Слишком много страниц. Уточните фильтр.');
  }

  void close() {
    _http.close();
  }
}

bool allowed(RowData user, String permission) =>
    (user['roles'] is List &&
        (user['roles'] as List).contains('super_admin')) ||
    (user['permissions'] is List &&
        (user['permissions'] as List).contains(permission));
