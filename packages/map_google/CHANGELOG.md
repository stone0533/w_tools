# Changelog

## 3.0.0

### Breaking
- 同一 `WMapZone` 内 marker id 重复时改为抛可读 `ArgumentError`（此前会静默丢 marker）。升级见 `docs/migrations/map_google-3.0.md`。

### Fixed
- 并发预加载 / 多 zone 共用 iconAsset 时共享一次解码且都重建图标；只换 controller 不再重置选中态与相机；同帧新选中不被 post-frame 清理。

## 2.0.1

### Fixed
- `example` 改为 hosted `w_tools_map: ^3.0.0`，本地 path override 移到
  `example/pubspec_overrides.yaml`；发布物里的示例可独立 `pub get`。

## 2.0.0

### Breaking
- `WMap.config` 的类型 `WMapConfig<T>` 更名为 `WMapOptions<T>`（字段不变）；迁移见
  `docs/migrations/map_google-2.0.md`。

## 1.0.0

- 初始版本：从 `w_tools_map` 拆出的 Google Maps 实现。
