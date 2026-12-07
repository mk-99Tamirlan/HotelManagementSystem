import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 12);
  final Map<String, Cookie> _cookies = {};
  HotelApi(String address, String origin)
      : server = _origin(address),
        webOrigin = _origin(origin);
  static Uri _origin(String value) {
    final uri = Uri.parse(value.trim());
    if (!['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const FormatException(
          'Укажите адрес сервера без пути, например http://localhost:8080');
    }
    if (uri.scheme == 'http' &&
        !['localhost', '127.0.0.1', '::1', '10.0.2.2'].contains(uri.host)) {
      throw const FormatException(
          'HTTP разрешён только для локального стенда или Android Emulator. Для удалённого сервера нужен доверенный HTTPS.');
    }
    return Uri.parse(uri.origin);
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
      final req =
          await _http.openUrl(method, uri).timeout(const Duration(seconds: 15));
      req.followRedirects = false;
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      req.headers.set('Origin', webOrigin.origin);
      req.headers.set('Referer', '${webOrigin.origin}/');
      final now = DateTime.now();
      _cookies.removeWhere((_, c) =>
          (c.maxAge != null && c.maxAge! <= 0) ||
          (c.expires != null && c.expires!.isBefore(now)));
      req.cookies.addAll(
          _cookies.values.where((c) => !c.secure || uri.scheme == 'https'));
      final csrf = _cookies['XSRF-TOKEN'];
      if (csrf != null && !['GET', 'HEAD', 'OPTIONS'].contains(method)) {
        req.headers.set('X-XSRF-TOKEN', Uri.decodeComponent(csrf.value));
      }
      headers.forEach((k, v) => req.headers.set(k, v));
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final response = await req.close().timeout(const Duration(seconds: 35));
      for (final c in response.cookies) {
        if ((c.maxAge != null && c.maxAge! <= 0) ||
            (c.expires != null && c.expires!.isBefore(DateTime.now()))) {
          _cookies.remove(c.name);
        } else {
          _cookies[c.name] = c;
        }
      }
      final raw = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 35));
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
          'Сервер не ответил вовремя. Проверьте состояние Docker и сеть. Для операций записи сначала проверьте результат на сервере.');
    } on HandshakeException {
      throw const ApiException(
          0, 'Ошибка TLS. Проверьте доверие к сертификату и имя сервера.');
    } on SocketException {
      throw const ApiException(
          0, 'Нет соединения с сервером. Проверьте адрес и запуск Nginx.');
    } on HttpException {
      throw const ApiException(0,
          'Соединение прервано. Проверьте результат операции перед повтором.');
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
    _cookies.clear();
    await csrf();
    return resourceOf(
        await post('login', {'email': email, 'password': password}));
  }

  Future<RowData> register(RowData body) async {
    _cookies.clear();
    await csrf();
    return resourceOf(await post('register', body));
  }

  Future<void> logout() async {
    try {
      await post('logout');
    } finally {
      _cookies.clear();
    }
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
    _cookies.clear();
    _http.close(force: true);
  }
}

bool allowed(RowData user, String permission) =>
    (user['roles'] is List &&
        (user['roles'] as List).contains('super_admin')) ||
    (user['permissions'] is List &&
        (user['permissions'] as List).contains(permission));
