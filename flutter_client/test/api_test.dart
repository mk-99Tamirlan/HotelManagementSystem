import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_flutter/api.dart';
import 'package:hotel_flutter/models.dart';

void main() {
  test('Native Sanctum login, CSRF, rotated session, pagination and logout',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final origin = 'http://127.0.0.1:${server.port}';
    final api = HotelApi(origin, origin);
    var authenticated = false;
    var pages = 0;
    var mutations = 0;
    final errors = <String>[];
    server.listen((request) async {
      final response = request.response;
      final path = request.uri.path;
      final cookies = {for (final c in request.cookies) c.name: c.value};
      void json(Object value, [int status = 200]) {
        response.statusCode = status;
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode(value));
      }

      try {
        if (request.headers.value('origin') != origin)
          errors.add('Wrong origin');
        if (path == '/sanctum/csrf-cookie') {
          response.cookies.add(Cookie('XSRF-TOKEN', 'csrf%3D')..path = '/');
          response.cookies.add(Cookie('hotel_session', 'before')
            ..path = '/'
            ..httpOnly = true);
          response.statusCode = 204;
        } else if (path == '/api/v1/login') {
          final body = jsonDecode(await utf8.decoder.bind(request).join());
          if (body['email'] != 'admin@hotel.test' ||
              body['password'] != 'test-only-password' ||
              cookies['hotel_session'] != 'before' ||
              request.headers.value('x-xsrf-token') != 'csrf=') {
            errors.add('Login payload or CSRF missing');
            json({'message': 'Bad request'}, 419);
          } else {
            authenticated = true;
            response.cookies.add(Cookie('hotel_session', 'after')
              ..path = '/'
              ..httpOnly = true);
            response.cookies.add(Cookie('XSRF-TOKEN', 'new%3D')..path = '/');
            json({
              'data': {
                'id': 1,
                'name': 'admin',
                'roles': ['admin'],
                'permissions': ['rooms.view']
              }
            });
          }
        } else if (!authenticated || cookies['hotel_session'] != 'after') {
          json({'message': 'Unauthenticated'}, 401);
        } else if (path == '/api/v1/rooms') {
          pages++;
          final page = int.parse(request.uri.queryParameters['page']!);
          json({
            'data': [
              {'id': page}
            ],
            'last_page': 2
          });
        } else if (path == '/api/v1/bookings') {
          final body = jsonDecode(await utf8.decoder.bind(request).join());
          if (request.headers.value('x-xsrf-token') != 'new=' ||
              body['room_id'] != 2)
            errors.add('Mutation missing CSRF or room_id');
          mutations++;
          json({'id': 3}, 201);
        } else if (path == '/api/v1/logout') {
          if (request.headers.value('x-xsrf-token') != 'new=')
            errors.add('Logout CSRF missing');
          authenticated = false;
          response.statusCode = 204;
        } else if (path == '/api/v1/forbidden') {
          json({'message': 'Forbidden'}, 403);
        } else {
          json({'message': 'Not found'}, 404);
        }
      } catch (e) {
        errors.add(e.toString());
        response.statusCode = 500;
      }
      await response.close();
    });
    try {
      final user = await api.login('admin@hotel.test', 'test-only-password');
      expect(user['id'], 1);
      expect(allowed(user, 'rooms.view'), isTrue);
      expect(allowed(user, 'rooms.manage'), isFalse);
      expect((await api.all('rooms')).map((r) => r['id']).toList(), [1, 2]);
      expect(pages, 2);
      expect((await api.post('bookings', {'room_id': 2}))['id'], 3);
      expect(mutations, 1);
      await expectLater(api.get('forbidden'),
          throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)));
      await api.logout();
      await expectLater(api.get('rooms'),
          throwsA(isA<ApiException>().having((e) => e.status, 'status', 401)));
      expect(errors, isEmpty);
    } finally {
      api.close();
      await server.close(force: true);
    }
  });
  test('KZT formatting and permission model', () {
    expect(money('1016000.00'), '1 016 000.00 ₸');
    expect(money('-12.5'), '-12.50 ₸');
    expect(money(null), '—');
    expect(
        allowed({
          'roles': ['super_admin'],
          'permissions': []
        }, 'users.manage'),
        isTrue);
    expect(
        rowsOf({
          'data': [
            {'id': 1}
          ]
        }).single['id'],
        1);
    expect(
        resourceOf({
          'data': {'id': 2}
        })['id'],
        2);
  });
  test('Plain HTTP is restricted to local development addresses', () {
    expect(() => HotelApi('http://example.com', 'http://localhost:8080'),
        throwsFormatException);
    expect(
        () => HotelApi(
            'https://hotel.example.test/api', 'https://hotel.example.test'),
        throwsFormatException);
    final api = HotelApi('http://10.0.2.2:8080', 'http://localhost:8080');
    api.close();
  });
}
