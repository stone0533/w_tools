# w_tools_map

[![pub package](https://img.shields.io/pub/v/w_tools_map.svg)](https://pub.dev/packages/w_tools_map)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

`w_tools_map` 是 w_tools 的**地图接口层**，只包含平台无关的模型：

- `WMapItem`：业务模型实现 id / 名称 / 经纬度；
- `WMapItemMapper<T>`：为 `json_serializable` 等生成模型提供字段映射。

它**不依赖** `google_maps_flutter`，也不包含 `WMap` 组件。

Google Maps 实现：

```text
w_tools_map_google → WMap / WMapZone / WMapOptions / Google 类型
```

## 为什么拆成两个包

`w_tools_map` 只放平台无关模型；`w_tools_map_google` 才依赖 `google_maps_flutter`（带原生代码）。
只做模型 / 纯 Dart 测试时不必拉 Flutter 与原生地图 SDK。拆分理由与复核结论见
[ADR-0006](https://github.com/stone0533/w_tools/blob/main/docs/adr/0006-package-topology.md)。

## 安装

只使用模型：

```bash
flutter pub add w_tools_map
```

需要地图组件时：

```bash
flutter pub add w_tools_map w_tools_map_google
```

## 使用模型

```dart
import 'package:w_tools_map/w_tools_map.dart';

class Shop implements WMapItem {
  Shop({this.id, this.name, this.latitude, this.longitude});

  @override
  final String? id;

  @override
  final String? name;

  @override
  final double? latitude;

  @override
  final double? longitude;
}
```

生成模型不实现 `WMapItem` 时：

```dart
final mapper = WMapItemMapper<ShopDto>(
  id: (m) => m.id,
  name: (m) => m.name,
  position: (m) => (latitude: m.lat, longitude: m.lng),
);
```

### 默认 mapper

`implements WMapItem` 时可以不传 `mapper`：`WMapZone` 使用 `wMapItemMapper<T>()`，markerId 依次回退
`id > name > 经纬度`（都缺时为 `0.0_0.0`），经纬度缺失的条目跳过。生成模型不实现 `WMapItem` 时传
`WMapItemMapper`，或用 `defaultMapItemMapper<T>()`（`T` 未实现时给出可读 `ArgumentError`）。
同一 `WMapZone` 内 marker id 必须唯一；重复 id 会抛 `ArgumentError`，不会静默丢 marker。

## 完整地图

见 [`w_tools_map_google`](https://github.com/stone0533/w_tools/blob/main/packages/map_google/README.md) 与 [`map_google/example`](https://github.com/stone0533/w_tools/tree/main/packages/map_google/example)。

## 历史迁移

升级前先看 [`docs/migrations/`](https://github.com/stone0533/w_tools/blob/main/docs/migrations/README.md)：
每个包的 breaking 变更都有「旧 → 新」对照，不只是变更清单。

## License

MIT
