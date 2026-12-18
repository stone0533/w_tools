# Map 模块文档

## 概述

Map 模块由 `w_tools_map`（接口 / 模型）+ `w_tools_map_google`（Google 实现）组成：
`WMapItem` / `WMapItemMapper` 在 `w_tools_map`，`WMap` / `WMapZone` / `WMapOptions` /
`WMapController` 在 `w_tools_map_google`。Google 实现基于 `google_maps_flutter`。组件职责仅限：渲染地图与 Marker、管理相机动画（选中/关闭时的平滑移动）、暴露 `GoogleMapController` 供外部控制。

**不内置任何业务 UI**（列表面板、选中浮起、空状态等）。业务方通过 `WMapOptions.onItemSelected` / `WMapOptions.onItemClosed` 接收事件后自行构建业务 UI。

依赖：只有 `w_tools_map_google` 依赖 `google_maps_flutter`；
`w_tools_map` 只包含平台无关模型。拆分理由与 2026-11-27 复核结论见
[`ADR-0006`](../adr/0006-package-topology.md)。

## 快速判断
- 地图 → `WMap` + `WMapZone`
- 业务侧选中 / 关闭 → `WMapController`
- 普通模型 → `WMapItemMapper`
- 不要直接用 `GoogleMap`；需要 Google Maps API Key
- 可运行示例：[packages/map_google/example](../../packages/map_google/example/README.md)

- 强制规则：根 [`AGENTS.md`](../../AGENTS.md)

## 模块结构

```text
packages/map/                         # 接口层
└── lib/src/map_item.dart             # WMapItem / WMapItemMapper

packages/map_google/                  # Google 实现
└── lib/src/
    ├── map.dart                      # WMap / WMapOptions / WMapController
    └── map_zone.dart                 # WMapZone / WMapIconAssets
```


---

## 1. WMapItem - 条目抽象基类

### 功能说明

业务数据模型实现此接口，提供地图渲染所需的必需字段。其他业务字段（营业时间、地址、标签等）由子类自行持有。

### 抽象字段

| 字段 | 类型 | 说明 |
|------|------|------|
| `id` | `String?` | 唯一标识，用于生成 `MarkerId` 及选中态一致性校验 |
| `name` | `String?` | 名称，用于 Marker 的 `InfoWindow` 标题 |
| `latitude` | `double?` | 纬度 |
| `longitude` | `double?` | 经度 |

### 默认 mapper

`WMapZone<T>(maps: ...)` 不传 `mapper` 时使用 `wMapItemMapper<T>()`：

- MarkerId 回退链：`id` > `name` > `'lat_lng'`（三者都缺时为 `0.0_0.0`；必须稳定）；
- 经纬度缺失的条目会被跳过（`isValid` 返回 false）；
- 同一 `WMapZone` 内 marker id 必须唯一，重复会抛 `ArgumentError`（不会静默丢 marker）。

生成模型不实现 `WMapItem` 时，传 `WMapItemMapper`，或用 `defaultMapItemMapper<T>()`
（`T` 未实现时抛出可读的 `ArgumentError`）。

### 使用示例

```dart
class StoreItem implements WMapItem {
  final String? mapZoneId;
  final String? name;
  final double? latitude;
  final double? longitude;
  final String? business;
  final String? address;

  const StoreItem({
    this.mapZoneId,
    this.name,
    this.latitude,
    this.longitude,
    this.business,
    this.address,
  });

  @override
  String? get id => mapZoneId;
  @override
  String? get name => this.name;
  @override
  double? get latitude => this.latitude;
  @override
  double? get longitude => this.longitude;
}
```

---

## 2. WMapZone - 地图区域类

### 功能说明

持有 `GoogleMapController`、`markers` 集合、地图数据列表 `maps`，支持外部复用、跨组件共享控制器状态及通过 `update` 刷新数据。

`T` 不要求实现 `WMapItem`；未实现时通过 `WMapItemMapper` 取 id / name / 经纬度。

### 核心字段

| 字段 | 类型 | 说明 |
|------|------|------|
| `googleMapController` | `GoogleMapController?` | Google 地图控制器（由 `WMap` 在 onMapCreated 时写入） |
| `markers` | `Set<Marker>` | Marker 集合 |
| `maps` | `List<T>?` | 地图数据列表 |
| `cameraPosition` | `CameraPosition?` | 初始相机位置；无可用条目时回落到 `initialCamera`（两者都空时为 null） |
| `icon` | `BitmapDescriptor?` | Marker 图标（为 null 时使用默认图标） |
| `iconAsset` | `String?` | 包内加载并缓存的资产图标路径 |
| `imagePixelRatio` | `double` | `iconAsset` 的像素密度 |
| `iconBuilder` | `BitmapDescriptor Function(T)?` | 按条目决定图标，优先级最高 |
| `mapper` | `WMapItemMapper<T>` | 从业务模型取地图字段 |
| `defaultZoom` | `double` | 默认缩放级别，默认 `11` |
| `initialCamera` | `CameraPosition?` | 无可用条目时的占位相机；有数据仍取首条目 + `defaultZoom` |

### 核心方法

| 方法 | 说明 |
|------|------|
| `WMapZone({...})` | 构造函数，自动调用 `initMap()` |
| `initMap()` | 依据 `maps` 生成 `markers`，首个条目作为初始相机位置（`maps` 为空时回落到 `initialCamera`） |
| `update(maps)` | 更新数据并重新初始化 |
| `addMarkerTapListener(listener)` | 注册 Marker 点击回调（支持多个 `WMap` 共享同一 zone） |
| `removeMarkerTapListener(listener)` | 移除 Marker 点击回调 |
| `addDataUpdatedListener(listener)` | 注册数据更新监听 |
| `removeDataUpdatedListener(listener)` | 移除数据更新监听 |

### 使用示例

```dart
final zone = WMapZone<StoreItem>(
  zoneId: 'zone_1',
  name: '香港',
  maps: storeList,
  icon: customIcon,
);

// 数据刷新
zone.update(newStoreList);
```

---

## 3. WMap - 地图组件

### 功能说明

基于 `GoogleMap` 封装的通用地图组件。交互行为：

- 点击 Marker → 选中该条目 + 地图居中（纬度上移 `selectLatOffset` 以露出底部内容）+ 打开 InfoWindow
- 选中/关闭时通过 `WMapOptions` 回调通知业务方，由业务方构建 UI
- 数据更新后若选中条目已不在 `maps` 中，自动清除选中态

### 构造参数

| 参数 | 类型 | 说明 |
|------|------|------|
| `config` | `WMapOptions<T>` | 组件配置 |
| `zone` | `WMapZone<T>` | 地图区域 |
| `controller` | `WMapController<T>?` | 可选，业务侧选中 / 关闭选中 |

### 业务侧控制

`WMap` 本身没有 `closeSelection`；选中和关闭通过 `WMapController`：

```dart
final mapController = WMapController<StoreItem>();

WMap<StoreItem>(
  config: mapConfig,
  zone: zone,
  controller: mapController,
);

mapController.select(store);
mapController.closeSelection(store);
```

`WMapController.isAttached` 可判断是否已挂载；未挂载时调用无效果。

### 使用示例

```dart
WMap<StoreItem>(
  config: mapConfig,
  zone: zone,
);
```

---

## 4. WMapOptions - 配置类

### 功能说明

配置 `WMap` 的相机行为与事件回调，不包含任何 UI 样式配置。`T` 不要求实现 `WMapItem`。

### 配置字段

| 字段 | 默认值 | 说明 |
|------|--------|------|
| `selectZoom` | `12` | 选中条目时的缩放级别 |
| `closeZoom` | `11` | 关闭选中条目时的缩放级别 |
| `selectLatOffset` | `0.0` | 选中条目时的纬度偏移（向上偏移；0 表示 Marker 居中） |
| `onItemSelected` | `null` | 选中条目回调 `ValueChanged<T>?` |
| `onItemClosed` | `null` | 关闭选中条目回调 `ValueChanged<T>?` |
| `onMapTap` | `null` | 点击地图回调 `ValueChanged<LatLng>?`（参数是点击坐标） |
| `padding` | `EdgeInsets.zero` | 地图内边距（用于避开面板 / 底部卡片） |

### 使用示例

```dart
final mapConfig = WMapOptions<StoreItem>(
  selectZoom: 12,
  closeZoom: 11,
  selectLatOffset: 0.03,
  onItemSelected: (item) => print('选中: ${item.name}'),
  onItemClosed: (item) => print('关闭: ${item.name}'),
);
```

---

## 5. WMapController - 业务侧控制

### 功能说明

`WMap` 本身没有 `closeSelection`；业务 UI 通过 `WMapController` 选中 / 关闭 marker。

### 方法

| 方法 | 说明 |
|------|------|
| `select(item)` | 选中条目：相机移动到该条目、打开 InfoWindow、触发 `onItemSelected` |
| `closeSelection(item)` | 关闭选中：清除选中、隐藏 InfoWindow、复位相机、触发 `onItemClosed` |
| `isAttached` | 是否已挂载到 `WMap` |

未挂载时调用 `select` / `closeSelection` 不会抛异常，但也不会产生地图动作。

```dart
final controller = WMapController<StoreItem>();

WMap<StoreItem>(
  config: mapConfig,
  zone: zone,
  controller: controller,
);

controller.select(stores.first);
controller.closeSelection(stores.first);
```

---

## 完整使用示例

```dart
import 'package:w_tools_map/w_tools_map.dart';
import 'package:w_tools_map_google/w_tools_map_google.dart';

/// 1. 业务数据模型（见 WMapItem 示例）

/// 2. 构建配置
final mapConfig = WMapOptions<StoreItem>(
  onItemSelected: (item) {
    // 业务方自行展示列表面板 / 选中浮起等 UI
  },
  onItemClosed: (item) {
    // 关闭业务 UI
  },
);

/// 3. 构建区域
final zone = WMapZone<StoreItem>(
  zoneId: 'zone_1',
  name: '香港',
  maps: stores,
);

/// 4. 业务侧控制器
final mapController = WMapController<StoreItem>();

/// 5. 使用组件
WMap<StoreItem>(
  config: mapConfig,
  zone: zone,
  controller: mapController,
);

mapController.select(stores.first);
```

---

## 交互流程

```
点击地图 Marker
        │
        ▼
  选中该条目（_selected = item）
        │
        ▼
  地图居中（lat - selectLatOffset, zoom = selectZoom）+ 打开 InfoWindow
        │
        ▼
  触发 onItemSelected，业务方构建 UI

业务方调用 closeSelection(item)
        │
        ▼
  清除选中 + 复位相机（原纬度, zoom = closeZoom）+ 触发 onItemClosed
```

---

## 注意事项

- `WMapZone` 可在外部创建并复用；调用 `update(maps)` 可刷新数据并重建 markers。
- `WMap` 在 `initState` 注册 `zone` 的 Marker 点击回调，在 `dispose` 时移除。
- 选中态一致性：数据更新后若选中条目不在当前 `maps` 列表，会自动清除选中。
- Marker 图标默认使用 `BitmapDescriptor.defaultMarker`；`icon` 为 null 时生效。
- `latitude`/`longitude` 为 `double?`：默认 mapper 会跳过该条目（不再落到 `(0,0)`）；自定义 mapper 不传 `isValid` 时全部渲染。
- `closeSelection` 会先隐藏该 marker 的 InfoWindow，再复位相机并触发 `onItemClosed`。

---

## 相关文档

- [w_tools_ui — WListView / WScaffold](ui_module.md)：地图页面的布局容器通常来自 ui 子包。
- [w_tools_core — WPlatform](core_module.md)：地图功能依赖原生平台（Android / iOS），Web / 桌面端不支持。

---

相关文档：[模块索引](README.md) · [组件目录](components.md) · [接入约定](../conventions.md)
