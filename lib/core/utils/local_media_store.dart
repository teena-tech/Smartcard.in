import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:smartcard_flutter/core/utils/upload_url_resolver.dart';

/// Utilities for durable local media storage (outside OS temporary caches)
/// and synchronized in-memory/disk image cache eviction when media updates.
class LocalMediaStore {
  static const String _rootFolder = 'smartcard_media';

  /// Optional test hook to observe/override disk cache eviction without opening SQLite in FakeAsync tests.
  @visibleForTesting
  static Future<bool> Function(String url)? onEvictDiskCache;

  /// Copies a temporary/cropped image file into permanent application documents
  /// storage so local previews or pending uploads survive app restarts.
  static Future<String> persistPickedMedia(
    String sourcePath, {
    String category = 'profile',
  }) async {
    final clean = sourcePath.trim();
    if (kIsWeb || clean.isEmpty) return sourcePath;
    if (clean.startsWith('http://') ||
        clean.startsWith('https://') ||
        clean.startsWith('data:') ||
        clean.startsWith('content://')) {
      return sourcePath;
    }

    final normalizedPath = clean.replaceFirst('file://', '');
    try {
      final srcFile = File(normalizedPath);
      if (!await srcFile.exists()) return sourcePath;

      final docsDir = await getApplicationDocumentsDirectory();
      final targetDir = Directory(p.join(docsDir.path, _rootFolder, category));
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }

      // Already persisted in permanent store
      if (p.isWithin(targetDir.path, srcFile.path)) {
        return srcFile.path;
      }

      final ext = p.extension(srcFile.path).isNotEmpty
          ? p.extension(srcFile.path)
          : '.jpg';
      final destPath = p.join(
        targetDir.path,
        '${category}_${DateTime.now().microsecondsSinceEpoch}$ext',
      );
      final copied = await srcFile.copy(destPath);
      return copied.path;
    } catch (_) {
      // Safe fallback (e.g. headless unit tests without path_provider channel)
      return normalizedPath;
    }
  }

  /// Safely deletes a locally persisted media copy managed by [LocalMediaStore].
  static Future<void> deleteOwnedFile(String? path) async {
    final clean = (path ?? '').trim().replaceFirst('file://', '');
    if (kIsWeb || clean.isEmpty || !clean.contains(_rootFolder)) return;
    try {
      final f = File(clean);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  /// Evicts both Flutter's in-memory ImageCache and CachedNetworkImage disk/memory
  /// entries for the supplied URLs (unversioned, stripped, and current versioned).
  static Future<void> evictImageCaches(
    Iterable<String?> rawOrUrls, {
    required String type,
  }) async {
    final candidates = <String>{};
    for (final raw in rawOrUrls) {
      final trimmed = (raw ?? '').trim();
      if (trimmed.isEmpty ||
          trimmed.toLowerCase() == 'null' ||
          trimmed.startsWith('data:') ||
          UploadUrlResolver.isLocalFilePath(trimmed)) {
        continue;
      }
      final unversioned = UploadUrlResolver.resolve(trimmed, type: type);
      final versioned = UploadUrlResolver.resolveVersioned(trimmed, type: type);
      final strippedRaw = UploadUrlResolver.stripCacheBuster(trimmed);
      final strippedResolved = UploadUrlResolver.stripCacheBuster(unversioned);

      for (final u in [trimmed, unversioned, versioned, strippedRaw, strippedResolved]) {
        if (u.startsWith('http://') || u.startsWith('https://')) {
          candidates.add(u);
        }
      }
    }

    for (final url in candidates) {
      try {
        PaintingBinding.instance.imageCache.evict(NetworkImage(url));
        PaintingBinding.instance.imageCache.evict(CachedNetworkImageProvider(url));
      } catch (_) {}
    }

    if (candidates.isNotEmpty) {
      final evictDisk = onEvictDiskCache ?? CachedNetworkImage.evictFromCache;
      await runZonedGuarded(
        () async {
          await Future.wait(
            candidates.map(
              (url) => evictDisk(url)
                  .timeout(const Duration(milliseconds: 350), onTimeout: () => false)
                  .catchError((_) => false),
            ),
          ).timeout(const Duration(milliseconds: 500), onTimeout: () => const []);
        },
        (_, _) {},
      );
    }
  }
}
