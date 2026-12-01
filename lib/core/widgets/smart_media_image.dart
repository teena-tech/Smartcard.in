import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:smartcard_flutter/core/utils/safe_base64.dart';
import 'package:smartcard_flutter/core/utils/upload_url_resolver.dart';

/// Shared image widget supporting:
/// 1) Immediate local file preview (`FileImage` with 0ms UI update)
/// 2) Data URIs (base64 memory images)
/// 3) Cache-busted network images where `?v=<version>` is preserved in both
///    `imageUrl`, `cacheKey`, and widget `ValueKey` so replaced URLs never render stale bytes.
class SmartMediaImage extends StatelessWidget {
  final String? imageUrl;
  final String? localFilePath;
  final String mediaType;
  final int? imageVersion;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Widget Function(BuildContext)? placeholderBuilder;
  final Widget Function(BuildContext)? errorBuilder;

  const SmartMediaImage({
    super.key,
    this.imageUrl,
    this.localFilePath,
    required this.mediaType,
    this.imageVersion,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.placeholderBuilder,
    this.errorBuilder,
  });

  Widget _fallback(BuildContext context) {
    if (errorBuilder != null) return errorBuilder!(context);
    if (placeholderBuilder != null) return placeholderBuilder!(context);
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    // 1. Instant local file preview takes priority while active
    final rawLocal = (localFilePath ?? '').trim();
    if (!kIsWeb && rawLocal.isNotEmpty && rawLocal.toLowerCase() != 'null') {
      final cleanLocal = rawLocal.replaceFirst('file://', '');
      try {
        final file = File(cleanLocal);
        if (file.existsSync()) {
          return Image.file(
            file,
            key: ValueKey('local_${mediaType}_$cleanLocal'),
            width: width,
            height: height,
            fit: fit,
            filterQuality: FilterQuality.high,
            isAntiAlias: true,
            gaplessPlayback: true,
            errorBuilder: (ctx, _, _) => _fallback(ctx),
          );
        }
      } catch (_) {}
    }

    // 2. Remote / data URI / resolved relative server path
    final rawRemote = (imageUrl ?? '').trim();
    if (rawRemote.isEmpty ||
        rawRemote.toLowerCase() == 'null' ||
        rawRemote.toLowerCase() == 'undefined') {
      return _fallback(context);
    }

    final resolved = UploadUrlResolver.resolve(
      rawRemote,
      type: mediaType,
    );
    if (resolved.isEmpty) {
      return _fallback(context);
    }

    if (resolved.startsWith('data:image') || resolved.startsWith('data:')) {
      final bytes = safeBase64Decode(resolved);
      if (bytes == null || bytes.isEmpty) return _fallback(context);
      return Image.memory(
        bytes,
        key: ValueKey('b64_${mediaType}_${resolved.hashCode}'),
        width: width,
        height: height,
        fit: fit,
        filterQuality: FilterQuality.high,
        isAntiAlias: true,
        gaplessPlayback: true,
        errorBuilder: (ctx, _, _) => _fallback(ctx),
      );
    }

    if (!kIsWeb && UploadUrlResolver.isLocalFilePath(resolved)) {
      final cleanLocal = resolved.replaceFirst('file://', '');
      try {
        final file = File(cleanLocal);
        if (file.existsSync()) {
          return Image.file(
            file,
            key: ValueKey('resolved_file_${mediaType}_$cleanLocal'),
            width: width,
            height: height,
            fit: fit,
            filterQuality: FilterQuality.high,
            isAntiAlias: true,
            gaplessPlayback: true,
            errorBuilder: (ctx, _, _) => _fallback(ctx),
          );
        }
      } catch (_) {}
      return _fallback(context);
    }

    if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
      final versionedUrl = UploadUrlResolver.appendCacheBuster(
        resolved,
        version: imageVersion,
      );
      return CachedNetworkImage(
        key: ValueKey('net_${mediaType}_$versionedUrl'),
        imageUrl: versionedUrl,
        cacheKey: versionedUrl,
        width: width,
        height: height,
        fit: fit,
        filterQuality: FilterQuality.high,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        useOldImageOnUrlChange: false,
        placeholder: placeholderBuilder != null
            ? (ctx, _) => placeholderBuilder!(ctx)
            : null,
        errorWidget: (ctx, _, _) => _fallback(ctx),
      );
    }

    return _fallback(context);
  }
}
