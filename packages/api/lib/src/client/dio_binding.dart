import 'package:dio/dio.dart';

/// 记录已被 DioRegistry 关闭的 Dio。
///
/// 拦截器（WTokenInterceptor / WRetryInterceptor）在旧 Dio 关闭后允许重新绑定，
/// 这样 `replace: true` / dispose 后重建时可以复用同一个长生命周期拦截器实例。
final Expando<bool> _closed = Expando<bool>('wToolsDioClosed');

/// 在关闭前登记，供拦截器的 bindDio 判断能否重新绑定。
void markDioClosed(Dio dio) {
  _closed[dio] = true;
}

/// [dio] 是否已经被 registry 关闭。
bool isDioClosed(Dio dio) => _closed[dio] ?? false;
