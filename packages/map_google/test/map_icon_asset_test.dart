import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:w_tools_map/w_tools_map.dart';
import 'package:w_tools_map_google/w_tools_map_google.dart';

class _Shop implements WMapItem {
  const _Shop(this.value);

  final String value;

  @override
  String? get id => value;
  @override
  String? get name => value;
  @override
  double? get latitude => 31.2;
  @override
  double? get longitude => 121.5;
}

// 1x1 透明 PNG
const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('preload 按 asset@pixelRatio 缓存：同 key 只加载一次', () async {
    final bytes = base64Decode(_pngBase64);
    var loads = 0;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      loads++;
      return ByteData.view(Uint8List.fromList(bytes).buffer);
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));

    await WMapIconAssets.preload(['assets/test_icon.png'], imagePixelRatio: 2);
    await WMapIconAssets.preload(['assets/test_icon.png'], imagePixelRatio: 2);
    expect(loads, 1, reason: '同一 asset + pixelRatio 应命中缓存');

    await WMapIconAssets.preload(['assets/test_icon.png'], imagePixelRatio: 3);
    expect(loads, 2, reason: 'pixelRatio 不同时 key 不应互相顶掉');
  });

  test('两个 zone 同时遇到未缓存的同一 iconAsset 时都会换上解码后的图标', () async {
    final bytes = base64Decode(_pngBase64);
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      return ByteData.view(Uint8List.fromList(bytes).buffer);
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));

    WMapZone<_Shop> make() => WMapZone<_Shop>(
      maps: const [_Shop('a')],
      mapper: wMapItemMapper<_Shop>(),
      iconAsset: 'assets/concurrent_icon.png',
      imagePixelRatio: 2,
    );

    final first = make();
    final second = make();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(first.markers.single.icon, isNot(BitmapDescriptor.defaultMarker));
    expect(second.markers.single.icon, isNot(BitmapDescriptor.defaultMarker));
  });

  test('preload 后 iconAsset 直接使用缓存图标，而不是默认 Marker', () async {
    final bytes = base64Decode(_pngBase64);
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      return ByteData.view(Uint8List.fromList(bytes).buffer);
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));

    await WMapIconAssets.preload(['assets/test_icon.png'], imagePixelRatio: 2);

    final zone = WMapZone<_Shop>(
      maps: const [_Shop('a')],
      mapper: wMapItemMapper<_Shop>(),
      iconAsset: 'assets/test_icon.png',
      imagePixelRatio: 2,
    );

    expect(zone.markers, hasLength(1));
    expect(zone.markers.single.icon, isNot(BitmapDescriptor.defaultMarker));
  });
}
