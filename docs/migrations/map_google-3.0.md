# map_google 3.0 迁移：重复 marker id 改为抛错

`w_tools_map_google 3.0.0` 不再静默合并重复的 marker id：同一 `WMapZone` 内出现重复 id 时，
构造 / `initMap` 会抛 `ArgumentError`，报错信息包含冲突的 id 与原因。

这是为了修掉「默认 mapper 按 name / 经纬度回退，同名或同坐标的数据只留下一个 marker」的静默丢数据问题。

## 怎么修

1. 给业务模型提供唯一 `id`，并让 `WMapItemMapper.id` 返回它；
2. 如果使用默认 mapper（模型实现 `WMapItem`），确保 `WMapItem.id` 非空且唯一；
3. 确实没有稳定 id 时，在模型里生成/保存一个稳定唯一 id（不要用 `hashCode`）。

```dart
final mapper = WMapItemMapper<Shop>(
  id: (s) => s.id, // 唯一且稳定
  name: (s) => s.name,
  position: (s) => (latitude: s.lat, longitude: s.lng),
);
```
