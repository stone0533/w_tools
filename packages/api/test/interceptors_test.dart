import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:w_tools_api/w_tools_api.dart';

/// 最简单的 mock HttpClientAdapter — 返回固定响应
class _First401ThenOkAdapter implements HttpClientAdapter {
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      '{"ok":true}',
      calls == 1 ? 401 : 200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _MockAdapter implements HttpClientAdapter {
  final int statusCode;
  final String responseBody = '{"ok": true}';
  final Map<String, List<String>> responseHeaders = const {};

  _MockAdapter({this.statusCode = 200});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    // 记录收到的请求头和 contentType
    _lastRequestHeaders = Map<String, String>.from(options.headers);
    _lastContentType = options.contentType;

    return ResponseBody(
      Stream.value(Uint8List.fromList(utf8.encode(responseBody))),
      statusCode,
      headers: responseHeaders,
    );
  }

  @override
  void close({bool force = false}) {}

  Map<String, String>? _lastRequestHeaders;
  String? _lastContentType;
}

/// 只有带着预期 token 才放行的 adapter：记录每次请求的 Authorization
class _TokenAwareAdapter implements HttpClientAdapter {
  _TokenAwareAdapter(this.expectedAuthorization, {this.unauthorizedStatus = 401});

  final String expectedAuthorization;
  final int unauthorizedStatus;
  int calls = 0;
  final List<Object?> authorizations = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    final authorization = options.headers['Authorization'];
    authorizations.add(authorization);
    final authorized = authorization == expectedAuthorization;
    return ResponseBody.fromString(
      authorized ? '{"ok":true}' : '{"error":"unauthorized"}',
      authorized ? 200 : unauthorizedStatus,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  tearDown(DioRegistry.clearCache);

  group('WTokenInterceptor', () {
    test('onRequest 添加 Authorization header', () async {
      final adapter = _MockAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'my_token_value',
        ),
      );

      await dio.get('https://example.com/api');

      expect(
        adapter._lastRequestHeaders!['Authorization'],
        'Bearer my_token_value',
      );
    });

    test('onRequest 设置 contentType 为 application/json', () async {
      final adapter = _MockAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'token',
        ),
      );

      await dio.post('https://example.com/api', data: {'a': 1});

      // Content-Type 由 Dio 的 ImplyContentTypeInterceptor 推断；同时断言 token
      // 拦截器确实注入了 Authorization，避免 onRequest 被清空时本用例仍绿。
      expect(adapter._lastContentType, 'application/json');
      expect(adapter._lastRequestHeaders!['Authorization'], 'Bearer token');
    });

    test('tokenGetter 返回 null 时不添加 Authorization', () async {
      final adapter = _MockAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => null,
        ),
      );

      await dio.get('https://example.com/api');

      expect(adapter._lastRequestHeaders!['Authorization'], isNull);
    });

    test('tokenGetter 返回空串时不添加 Authorization', () async {
      final adapter = _MockAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => '',
        ),
      );

      await dio.get('https://example.com/api');

      expect(adapter._lastRequestHeaders!['Authorization'], isNull);
    });

    test('显式 Authorization header 不被 tokenGetter 覆盖', () async {
      final adapter = _MockAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(dio: dio, tokenGetter: () => 'auto-token'),
      );

      await dio.get(
        'https://example.com/api',
        options: Options(headers: {'Authorization': 'Custom abc'}),
      );

      expect(adapter._lastRequestHeaders!['Authorization'], 'Custom abc');
    });

    test('onError 401 时触发 tokenClearer', () async {
      int clearCount = 0;

      final adapter = _MockAdapter(statusCode: 401);
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'expired_token',
          tokenClearer: () async {
            clearCount++;
          },
          tokenRefresher: () async => null, // 刷新失败 → 不触发重试（避免真实网络）
        ),
      );

      await expectLater(
        dio.get('https://example.com/api'),
        throwsA(isA<DioException>()),
      );

      expect(clearCount, 1);
    });

    test('tokenRefresher 为 null 时仍清除 token 并结束', () async {
      var clearCount = 0;
      final dio = Dio()..httpClientAdapter = _MockAdapter(statusCode: 401);
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'expired',
          tokenClearer: () async => clearCount++,
        ),
      );

      await expectLater(
        dio.get('https://example.com/api'),
        throwsA(isA<DioException>()),
      );
      expect(clearCount, 1);
    });

    test('maxAuthRetries=0 时清除 token 但不重试', () async {
      var clearCount = 0;
      var refreshCount = 0;
      final dio = Dio()..httpClientAdapter = _MockAdapter(statusCode: 401);
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'expired',
          tokenClearer: () async => clearCount++,
          tokenRefresher: () async {
            refreshCount++;
            return 'new';
          },
          maxAuthRetries: 0,
        ),
      );

      await expectLater(
        dio.get('https://example.com/api'),
        throwsA(isA<DioException>()),
      );
      expect(clearCount, 1);
      expect(refreshCount, 0);
    });

    test('tokenRefresher 抛异常时不逃逸，请求以原错误结束', () async {
      final adapter = _MockAdapter(statusCode: 401);
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'expired_token',
          tokenRefresher: () async => throw StateError('refresh failed'),
        ),
      );

      await expectLater(
        dio.get('https://example.com/api'),
        throwsA(isA<DioException>()),
      );
    });

    test('并发 401 只触发一次 tokenRefresher（single-flight）', () async {
      int authErrorCalled = 0;

      final adapter = _MockAdapter(statusCode: 401);
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'expired_token',
          tokenRefresher: () async {
            authErrorCalled++;
            await Future.delayed(const Duration(milliseconds: 50));
            return null;
          },
        ),
      );

      Future<void> fire() async {
        try {
          await dio.get('https://example.com/api');
        } catch (_) {}
      }

      await Future.wait([fire(), fire(), fire()]);

      expect(authErrorCalled, 1, reason: '并发 401 应共享同一次刷新');
    });

    test('长度正好 10 的 token 不在日志中完整输出', () async {
      final logs = <String>[];
      WApiSettings.logDebugHandler = (m) => logs.add(m.toString());

      final dio = Dio()..httpClientAdapter = _MockAdapter();
      dio.interceptors.add(
        WTokenInterceptor(tokenGetter: () => '1234567890'),
      );

      await dio.get('https://example.com/api');
      await Future.microtask(() {});

      expect(logs.join(), isNot(contains('1234567890')));
      expect(logs.join(), contains('***'));
    });

    test('FormData 请求 401 后能成功重放（不再因 finalize 抛错）', () async {
      // 同一个 Dio：第一次 401，重放时 200
      final adapter = _First401ThenOkAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://retry.example.com'))
        ..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'expired_token',
          tokenRefresher: () async => 'new_token',
        ),
      );

      final res = await dio.post(
        '/upload',
        data: FormData.fromMap({'a': 'b'}),
      );

      // 修复前：重放时 FormData 已 finalize → StateError → 请求以 401 失败
      expect(res.statusCode, 200);
      expect(adapter.calls, 2);
    });

    test('registry 创建时自动绑定 WTokenInterceptor，401 重试成功', () async {
      final adapter = _First401ThenOkAdapter();
      final registry = DioRegistry.forBaseUrl(
        'https://auto-bind.example.com',
        interceptors: [
          WTokenInterceptor(
            tokenGetter: () => 'expired',
            tokenRefresher: () async => 'new',
          ),
        ],
      );
      registry.dio.httpClientAdapter = adapter;

      final res = await registry.dio.post('/x', data: {'a': 1});
      expect(res.statusCode, 200);
      expect(adapter.calls, 2);
    });

    test('未绑定 Dio 且未注册 registry 时不再隐式创建实例', () async {
      final logs = <String>[];
      WApiSettings.logErrorHandler = (dynamic message) => logs.add('$message');

      final dio = Dio(BaseOptions(baseUrl: 'https://unbound.example.com'))
        ..httpClientAdapter = _MockAdapter(statusCode: 401);
      dio.interceptors.add(
        WTokenInterceptor(
          tokenGetter: () => 'expired',
          tokenRefresher: () async => 'new',
        ),
      );

      await expectLater(dio.post('/x'), throwsA(isA<DioException>()));
      expect(DioRegistry.maybeForBaseUrl('https://unbound.example.com'), isNull);
      expect(logs.join(), contains('未绑定 Dio'));
    });

    test('body 为 Stream 时放弃重放，按原错误结束', () async {
      final logs = <String>[];
      WApiSettings.logErrorHandler = (m) => logs.add(m.toString());

      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = _MockAdapter(statusCode: 401);
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'expired_token',
          tokenRefresher: () async => 'new_token',
        ),
      );

      await expectLater(
        dio.post('/upload', data: Stream<List<int>>.value([1, 2, 3])),
        throwsA(isA<DioException>()),
      );

      expect(logs.join(), contains('cannot be replayed'));
    });

    test('tokenGetter 返回纯空白时不注入 Authorization', () async {
      final adapter = _MockAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(dio: dio, tokenGetter: () => '   '),
      );

      await dio.get('https://example.com/api');

      expect(adapter._lastRequestHeaders!['Authorization'], isNull);
    });

    test('token 写入请求头前会 trim', () async {
      final adapter = _MockAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(dio: dio, tokenGetter: () => '  token-with-space  '),
      );

      await dio.get('https://example.com/api');

      expect(
        adapter._lastRequestHeaders!['Authorization'],
        'Bearer token-with-space',
      );
    });

    for (final blank in const ['', '   ']) {
      test('tokenRefresher 返回空白 ${jsonEncode(blank)} 时按刷新失败处理，不重试', () async {
        final adapter = _TokenAwareAdapter('Bearer fresh');
        var refreshes = 0;
        var clears = 0;
        var authFailures = 0;
        final dio = Dio(BaseOptions(baseUrl: 'https://blank-refresh.example.com'))
          ..httpClientAdapter = adapter;
        dio.interceptors.add(
          WTokenInterceptor(
            dio: dio,
            tokenGetter: () => 'expired',
            tokenClearer: () async => clears++,
            tokenRefresher: () async {
              refreshes++;
              return blank;
            },
            onAuthFailure: (_) => authFailures++,
          ),
        );

        await expectLater(
          dio.get('/secure'),
          throwsA(
            isA<DioException>().having(
              (error) => error.response?.statusCode,
              'statusCode',
              401,
            ),
          ),
        );

        expect(adapter.calls, 1, reason: '拿不到可用 token 时不应再发一次必然 401 的请求');
        expect(adapter.authorizations, ['Bearer expired']);
        expect(refreshes, 1);
        expect(clears, 1);
        expect(authFailures, 1);
      });
    }

    for (final header in const ['Basic abc', 'Bearer third-party']) {
      test('显式 Authorization（$header）的 401 不清理、不刷新、不重试', () async {
        var clears = 0;
        var refreshes = 0;
        var authFailures = 0;
        final adapter = _TokenAwareAdapter('Bearer fresh');
        final dio = Dio(
          BaseOptions(baseUrl: 'https://explicit-auth.example.com'),
        )..httpClientAdapter = adapter;
        dio.interceptors.add(
          WTokenInterceptor(
            dio: dio,
            tokenGetter: () => 'session-token',
            tokenClearer: () async => clears++,
            tokenRefresher: () async {
              refreshes++;
              return 'new';
            },
            onAuthFailure: (_) => authFailures++,
          ),
        );

        await expectLater(
          dio.get(
            '/secure',
            options: Options(headers: {'Authorization': header}),
          ),
          throwsA(
            isA<DioException>().having(
              (error) => error.response?.statusCode,
              'statusCode',
              401,
            ),
          ),
        );

        expect(adapter.calls, 1, reason: '不应改建会话 token 重试');
        expect(adapter.authorizations, [header]);
        expect(clears, 0, reason: '显式 Authorization 的 401 不应清 session token');
        expect(refreshes, 0);
        expect(authFailures, 0);
      });
    }

    test('显式 Authorization 且没有 session token 时也不触发刷新', () async {
      var refreshes = 0;
      final adapter = _TokenAwareAdapter('Bearer fresh');
      final dio = Dio(
        BaseOptions(baseUrl: 'https://explicit-auth-no-session.example.com'),
      )..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => null,
          tokenRefresher: () async {
            refreshes++;
            return 'new';
          },
        ),
      );

      await expectLater(
        dio.get(
          '/secure',
          options: Options(headers: {'Authorization': 'Basic abc'}),
        ),
        throwsA(isA<DioException>()),
      );

      expect(adapter.calls, 1);
      expect(refreshes, 0);
    });

    test('unauthorizedStatusCode 可自定义为 403', () async {
      final adapter = _TokenAwareAdapter(
        'Bearer fresh',
        unauthorizedStatus: 403,
      );
      final dio = Dio(
        BaseOptions(baseUrl: 'https://custom-unauth.example.com'),
      )..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'expired',
          tokenRefresher: () async => 'fresh',
          unauthorizedStatusCode: 403,
        ),
      );

      final response = await dio.get('/secure');

      expect(response.statusCode, 200);
      expect(adapter.calls, 2);
      expect(adapter.authorizations, ['Bearer expired', 'Bearer fresh']);
    });

    test('tokenRefresher 返回带空白的 token 时 trim 后再重试', () async {
      final adapter = _TokenAwareAdapter('Bearer fresh');
      final dio = Dio(BaseOptions(baseUrl: 'https://trim-refresh.example.com'))
        ..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'expired',
          tokenRefresher: () async => '  fresh  ',
        ),
      );

      final response = await dio.get('/secure');

      expect(response.statusCode, 200);
      expect(adapter.calls, 2);
      expect(adapter.authorizations, ['Bearer expired', 'Bearer fresh']);
    });
  });
  group('WTokenInterceptor 边界', () {
    test('刷新接口自身 401 不会自等待死锁', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://refresh-loop.example.com'))
        ..httpClientAdapter = _MockAdapter(statusCode: 401);
      var refreshes = 0;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'old',
          tokenRefresher: () async {
            refreshes++;
            await dio.get('/refresh'); // 401：不应再次触发刷新
            return 'new';
          },
        ),
      );

      await expectLater(
        dio.get('/x').timeout(const Duration(seconds: 3)),
        throwsA(isA<DioException>()),
      );
      expect(refreshes, 1);
    });

    test('二进制 body 不会被强制标成 application/json', () async {
      final adapter = _MockAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(WTokenInterceptor(tokenGetter: () => 't'));

      await dio.post('https://example.com/upload', data: Uint8List.fromList([1, 2, 3]));

      expect(adapter._lastContentType, isNot('application/json'));
      expect(adapter._lastRequestHeaders!['Authorization'], 'Bearer t');
    });
  });

  group('WTokenInterceptor.shouldRefresh', () {
    test('返回 false 时不清理、不刷新、不重试', () async {
      var refreshes = 0;
      var clears = 0;
      final adapter = _MockAdapter(statusCode: 401);
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'old',
          tokenClearer: () async => clears++,
          tokenRefresher: () async {
            refreshes++;
            return 'new';
          },
          shouldRefresh: (_) => false,
        ),
      );

      await expectLater(
        dio.get('https://example.com/secure'),
        throwsA(
          isA<DioException>().having(
            (error) => error.response?.statusCode,
            'statusCode',
            401,
          ),
        ),
      );

      expect(refreshes, 0);
      expect(clears, 0);
    });

    test('回调抛错时按不刷新处理，保留原始 401', () async {
      var refreshes = 0;
      final adapter = _MockAdapter(statusCode: 401);
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        WTokenInterceptor(
          dio: dio,
          tokenGetter: () => 'old',
          tokenRefresher: () async {
            refreshes++;
            return 'new';
          },
          shouldRefresh: (_) => throw StateError('policy failed'),
        ),
      );

      await expectLater(
        dio.get('https://example.com/secure'),
        throwsA(
          isA<DioException>().having(
            (error) => error.response?.statusCode,
            'statusCode',
            401,
          ),
        ),
      );
      expect(refreshes, 0);
    });
  });

  group('WTokenInterceptor 参数校验', () {
    test('maxAuthRetries 不能为负', () {
      expect(
        () => WTokenInterceptor(maxAuthRetries: -1),
        throwsAssertionError,
      );
    });
  });
}
