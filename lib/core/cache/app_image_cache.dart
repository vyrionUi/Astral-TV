import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Image disk cache for [CachedNetworkImage].
class AppImageCache {
  AppImageCache._();

  static CacheManager get manager => DefaultCacheManager();

  /// Pass to [CachedNetworkImage.cacheManager] / [CachedNetworkImageProvider].
  static CacheManager? get cacheManagerOrDefault => null;

  /// [ImageProvider] for network covers when not using [CachedNetworkImage].
  static CachedNetworkImageProvider imageProvider(
    String url, {
    Map<String, String>? headers,
    int? maxWidth,
    int? maxHeight,
  }) {
    return CachedNetworkImageProvider(
      url,
      headers: headers,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      cacheManager: cacheManagerOrDefault,
    );
  }
}
