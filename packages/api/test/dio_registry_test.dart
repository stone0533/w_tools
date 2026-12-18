// ignore_for_file: deprecated_member_use, deprecated_member_use_from_same_package

import 'package:flutter_test/flutter_test.dart';
import 'package:w_tools_api/w_tools_api.dart';

void main() {
  tearDown(() {
    DioRegistry.clearCache();
  });

  group('DioRegistry 配置冲突', () {
    test('命中缓存但 BaseOptions 不同时报错', () {
      DioRegistry.forBaseUrl(
        'https://conflict.example.com',
        options: BaseOptions(connectTimeout: const Duration(seconds: 1)),
      );

      expect(
        () => DioRegistry.forBaseUrl(
          'https://conflict.example.com',
          options: BaseOptions(connectTimeout: const Duration(seconds: 2)),
        ),
        throwsArgumentError,
      );
    });

    test('相同 BaseOptions 命中缓存不报错', () {
      final first = DioRegistry.forBaseUrl(
        'https://same.example.com',
        options: BaseOptions(connectTimeout: const Duration(seconds: 1)),
      );
      final second = DioRegistry.forBaseUrl(
        'https://same.example.com',
        options: BaseOptions(connectTimeout: const Duration(seconds: 1)),
      );
      expect(first, same(second));
    });

    test('同一 baseUrl 用不同 key 承载第二套 options / interceptors', () {
      final main = DioRegistry.forBaseUrl(
        'https://multi.example.com',
        options: BaseOptions(connectTimeout: const Duration(seconds: 1)),
        interceptors: [WLogInterceptor(parts: const {})],
      );
      final refresh = DioRegistry.forBaseUrl(
        'https://multi.example.com',
        key: 'refresh',
        options: BaseOptions(connectTimeout: const Duration(seconds: 30)),
      );

      expect(refresh, isNot(same(main)));
      expect(refresh.dio.options.connectTimeout, const Duration(seconds: 30));
      expect(
        DioRegistry.maybeForBaseUrl('https://multi.example.com'),
        same(main.dio),
      );
      expect(
        DioRegistry.maybeForBaseUrl('https://multi.example.com', key: 'refresh'),
        same(refresh.dio),
      );
    });

    test('同 key 的配置冲突仍然报错', () {
      DioRegistry.forBaseUrl(
        'https://key-conflict.example.com',
        key: 'refresh',
        options: BaseOptions(connectTimeout: const Duration(seconds: 1)),
      );
      expect(
        () => DioRegistry.forBaseUrl(
          'https://key-conflict.example.com',
          key: 'refresh',
          options: BaseOptions(connectTimeout: const Duration(seconds: 2)),
        ),
        throwsArgumentError,
      );
    });

    test('replace 只重建同 key，不影响默认桶', () {
      final main = DioRegistry.forBaseUrl('https://key-replace.example.com');
      final refresh = DioRegistry.forBaseUrl(
        'https://key-replace.example.com',
        key: 'refresh',
        options: BaseOptions(connectTimeout: const Duration(seconds: 10)),
      );

      final next = DioRegistry.forBaseUrl(
        'https://key-replace.example.com',
        key: 'refresh',
        options: BaseOptions(connectTimeout: const Duration(seconds: 20)),
        replace: true,
      );

      expect(next, isNot(same(refresh)));
      expect(
        DioRegistry.maybeForBaseUrl('https://key-replace.example.com'),
        same(main.dio),
      );
      expect(
        DioRegistry.maybeForBaseUrl('https://key-replace.example.com', key: 'refresh'),
        same(next.dio),
      );
    });

    test('replace 不带 key 只重建默认桶，不影响命名桶', () {
      final refresh = DioRegistry.forBaseUrl(
        'https://key-replace-default.example.com',
        key: 'refresh',
        options: BaseOptions(connectTimeout: const Duration(seconds: 10)),
      );

      final main = DioRegistry.forBaseUrl(
        'https://key-replace-default.example.com',
        replace: true,
        options: BaseOptions(connectTimeout: const Duration(seconds: 2)),
      );

      expect(main.dio.options.connectTimeout, const Duration(seconds: 2));
      expect(
        DioRegistry.maybeForBaseUrl(
          'https://key-replace-default.example.com',
          key: 'refresh',
        ),
        same(refresh.dio),
      );
    });

    test('dispose 带 key 只清一个桶，不带 key 清整个 baseUrl', () {
      final a = DioRegistry.forBaseUrl('https://key-dispose.example.com', key: 'a');
      final b = DioRegistry.forBaseUrl('https://key-dispose.example.com', key: 'b');

      DioRegistry.dispose('https://key-dispose.example.com', key: 'a');
      expect(
        DioRegistry.maybeForBaseUrl('https://key-dispose.example.com', key: 'a'),
        isNull,
      );
      expect(
        DioRegistry.maybeForBaseUrl('https://key-dispose.example.com', key: 'b'),
        same(b.dio),
      );

      DioRegistry.dispose('https://key-dispose.example.com');
      expect(
        DioRegistry.maybeForBaseUrl('https://key-dispose.example.com', key: 'b'),
        isNull,
      );
      expect(a, isA<DioRegistry>());
    });

    test('命中缓存但 interceptors 不同时报错', () {
      final log = WLogInterceptor(parts: const {});
      DioRegistry.forBaseUrl('https://interceptor-conflict.example.com', interceptors: [log]);

      expect(
        () => DioRegistry.forBaseUrl(
          'https://interceptor-conflict.example.com',
          interceptors: [WLogInterceptor(parts: const {})],
        ),
        throwsArgumentError,
      );
    });
  });

  group('DioRegistry', () {
    test('同一个 baseUrl 返回同一个实例', () {
      final util1 = DioRegistry.forBaseUrl('https://api.example.com');
      final util2 = DioRegistry.forBaseUrl('https://api.example.com');
      expect(util1, same(util2));
    });

    test('不同 baseUrl 返回不同实例', () {
      final util1 = DioRegistry.forBaseUrl('https://api.example.com');
      final util2 = DioRegistry.forBaseUrl('https://api.other.com');
      expect(util1, isNot(same(util2)));
    });

    test('dio getter 返回 Dio 实例', () {
      final util = DioRegistry.forBaseUrl('https://api.example.com');
      expect(util.dio, isA<Dio>());
    });

    test('自定义 BaseOptions 生效', () {
      final util = DioRegistry.forBaseUrl(
        'https://config.example.com',
        options: BaseOptions(
          connectTimeout: const Duration(milliseconds: 3000),
          receiveTimeout: const Duration(milliseconds: 10000),
        ),
      );
      expect(util.dio.options.baseUrl, 'https://config.example.com');
      expect(util.dio.options.connectTimeout, const Duration(milliseconds: 3000));
    });

    test('传入的 BaseOptions 不被修改，且注入 baseUrl', () {
      final options = BaseOptions(connectTimeout: const Duration(seconds: 1));
      final util = DioRegistry.forBaseUrl(
        'https://copy.example.com',
        options: options,
      );
      // 原实例保持不变（内部 copyWith 注入 baseUrl）
      expect(options.baseUrl, isEmpty);
      expect(util.dio.options.baseUrl, 'https://copy.example.com');
    });

    test('interceptors 被添加到 dio', () {
      final interceptor = WLogInterceptor(parts: const {});
      final util = DioRegistry.forBaseUrl(
        'https://interceptor.example.com',
        interceptors: [interceptor],
      );
      expect(
        util.dio.interceptors.whereType<WLogInterceptor>(),
        isNotEmpty,
      );
    });

    test('interceptors 按传入顺序挂载', () {
      final logInterceptor = WLogInterceptor(parts: const {});
      final tokenInterceptor = WTokenInterceptor(tokenGetter: () => 't');
      final util = DioRegistry.forBaseUrl(
        'https://order.example.com',
        interceptors: [logInterceptor, tokenInterceptor],
      );
      final mounted = util.dio.interceptors;
      expect(mounted.indexOf(logInterceptor), lessThan(mounted.indexOf(tokenInterceptor)));
    });

    test('dio.options 正确设置 baseUrl', () {
      final util = DioRegistry.forBaseUrl('https://base.example.com');
      expect(util.dio.options.baseUrl, 'https://base.example.com');
    });

    test('dispose 释放指定 baseUrl 的实例', () {
      DioRegistry.forBaseUrl('https://to-dispose.example.com');
      DioRegistry.dispose('https://to-dispose.example.com');
      // 再次 forBaseUrl 会创建新实例
      final util2 = DioRegistry.forBaseUrl('https://to-dispose.example.com');
      expect(util2, isA<DioRegistry>());
    });

    test('cacheTtl 到期后重新创建实例', () async {
      DioRegistry.cacheTtl = const Duration(milliseconds: 10);
      addTearDown(() => DioRegistry.cacheTtl = null);

      final a = DioRegistry.forBaseUrl('https://ttl.example.com');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final b = DioRegistry.forBaseUrl('https://ttl.example.com');

      expect(b, isNot(same(a)));
      expect(
        DioRegistry.maybeForBaseUrl('https://ttl.example.com'),
        same(b.dio),
      );
    });

    test('maybeForBaseUrl 对过期实例返回 null', () async {
      DioRegistry.cacheTtl = const Duration(milliseconds: 10);
      addTearDown(() => DioRegistry.cacheTtl = null);

      DioRegistry.forBaseUrl('https://ttl-maybe.example.com');
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(DioRegistry.maybeForBaseUrl('https://ttl-maybe.example.com'), isNull);
    });

    test('maxCachedInstances 按最近使用淘汰', () {
      DioRegistry.maxCachedInstances = 2;
      addTearDown(() => DioRegistry.maxCachedInstances = null);

      final a = DioRegistry.forBaseUrl('https://lru-a.example.com');
      DioRegistry.forBaseUrl('https://lru-b.example.com');

      // 命中 a 后，a 变成最近使用；再创建 c 时淘汰 b。
      DioRegistry.forBaseUrl('https://lru-a.example.com');
      final c = DioRegistry.forBaseUrl('https://lru-c.example.com');

      expect(DioRegistry.maybeForBaseUrl('https://lru-a.example.com'), same(a.dio));
      expect(DioRegistry.maybeForBaseUrl('https://lru-b.example.com'), isNull);
      expect(DioRegistry.maybeForBaseUrl('https://lru-c.example.com'), same(c.dio));
    });

    test('maxCachedInstances = 0 不缓存，且返回的实例可用', () async {
      DioRegistry.maxCachedInstances = 0;
      addTearDown(() => DioRegistry.maxCachedInstances = null);

      final registry = DioRegistry.forBaseUrl('https://no-cache.example.com');
      registry.dio.httpClientAdapter = _EchoAdapter();
      addTearDown(() => registry.dio.close(force: true));

      final response = await registry.dio.get<Map<String, dynamic>>('/x');

      expect(response.statusCode, 200);
      expect(DioRegistry.maybeForBaseUrl('https://no-cache.example.com'), isNull);
    });

    test('clearCache 清空所有缓存', () {
      DioRegistry.forBaseUrl('https://a.example.com');
      DioRegistry.forBaseUrl('https://b.example.com');
      DioRegistry.clearCache();
      // 再次访问会创建全新实例
      final util = DioRegistry.forBaseUrl('https://a.example.com');
      expect(util, isA<DioRegistry>());
    });

    test('transformTimeout 不同也算配置冲突', () {
      DioRegistry.forBaseUrl(
        'https://transform-timeout.example.com',
        options: BaseOptions(
          transformTimeout: const Duration(milliseconds: 100),
        ),
      );

      expect(
        () => DioRegistry.forBaseUrl(
          'https://transform-timeout.example.com',
          options: BaseOptions(
            transformTimeout: const Duration(milliseconds: 200),
          ),
        ),
        throwsArgumentError,
      );
    });

    test('语义相同的自定义 validateStatus 闭包仍算配置冲突，错误信息给出出路', () {
      DioRegistry.forBaseUrl(
        'https://validate.example.com',
        options: BaseOptions(validateStatus: (_) => true),
      );

      expect(
        () => DioRegistry.forBaseUrl(
          'https://validate.example.com',
          options: BaseOptions(validateStatus: (_) => true),
        ),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            allOf(
              contains('validateStatus'),
              contains('引用'),
              contains('replace: true'),
            ),
          ),
        ),
      );
    });

    test('复用同一个 validateStatus 函数实例时命中缓存', () {
      bool acceptAll(int? status) => true;
      final first = DioRegistry.forBaseUrl(
        'https://validate-same.example.com',
        options: BaseOptions(validateStatus: acceptAll),
      );

      final second = DioRegistry.forBaseUrl(
        'https://validate-same.example.com',
        options: BaseOptions(validateStatus: acceptAll),
      );

      expect(identical(first, second), isTrue);
    });

    test('queryParameters 不与调用方共享引用', () {
      final options = BaseOptions(queryParameters: {'locale': 'zh'});
      final registry = DioRegistry.forBaseUrl(
        'https://query-copy.example.com',
        options: options,
      );

      options.queryParameters['locale'] = 'en';

      expect(registry.dio.options.queryParameters['locale'], 'zh');
    });

    test('replace 会重建同 baseUrl 的实例', () {
      final first = DioRegistry.forBaseUrl(
        'https://replace.example.com',
        options: BaseOptions(connectTimeout: const Duration(seconds: 1)),
      );
      final second = DioRegistry.forBaseUrl(
        'https://replace.example.com',
        options: BaseOptions(connectTimeout: const Duration(seconds: 2)),
        replace: true,
      );

      expect(second, isNot(same(first)));
      expect(
        second.dio.options.connectTimeout,
        const Duration(seconds: 2),
      );
    });

    test('replace / dispose 后可以复用同一个 WTokenInterceptor / WRetryInterceptor', () {
      final token = WTokenInterceptor(tokenGetter: () => 't');
      final retry = WRetryInterceptor();
      final first = DioRegistry.forBaseUrl(
        'https://reuse-interceptor.example.com',
        interceptors: [token, retry],
      );

      final second = DioRegistry.forBaseUrl(
        'https://reuse-interceptor.example.com',
        interceptors: [token, retry],
        replace: true,
      );
      expect(second, isNot(same(first)));
      expect(second.dio.interceptors, containsAll(<Interceptor>[token, retry]));

      DioRegistry.dispose('https://reuse-interceptor.example.com');
      final third = DioRegistry.forBaseUrl(
        'https://reuse-interceptor.example.com',
        interceptors: [token, retry],
      );
      expect(third.dio.interceptors, containsAll(<Interceptor>[token, retry]));
    });
  });
}

class _EchoAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{}',
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}
