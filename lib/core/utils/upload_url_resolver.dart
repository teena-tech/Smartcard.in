import 'package:smartcard_flutter/core/services/api_config.dart';

class UploadUrlResolver {
  static const String _sharedUploadsDir = 'shared-uploads';
  static const Set<String> _sharedTopLevelDirs = {
    'users',
    'support',
    'messages',
    'card-bg',
    'templates',
    'welcome_slides',
    'agents',
    'agent-processes',
  };

  static int _cacheVersion = DateTime.now().millisecondsSinceEpoch;
  static String get cacheBuster => _cacheVersion.toString();
  static int get cacheVersion => _cacheVersion;

  static void bustCache() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _cacheVersion = now > _cacheVersion ? now : _cacheVersion + 1;
  }

  /// Returns true only for actual device-local filesystem / content URIs,
  /// never for server-relative paths like `/shared-uploads/...` or `/uploads/...`.
  static bool isLocalFilePath(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.startsWith('file://') || trimmed.startsWith('content://')) {
      return true;
    }
    if (RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(trimmed)) {
      return true;
    }
    if (!trimmed.startsWith('/')) return false;
    final withoutLeading = trimmed.replaceFirst(RegExp(r'^/+'), '').toLowerCase();
    final firstSegment = withoutLeading.split('/').first;
    if (firstSegment == _sharedUploadsDir ||
        firstSegment == 'uploads' ||
        _sharedTopLevelDirs.contains(firstSegment)) {
      return false;
    }
    return true;
  }

  static String resolveVersioned(
    String? value, {
    required String type,
    String? fallback = '',
    int? version,
  }) {
    return resolve(
      value,
      type: type,
      fallback: fallback,
      versioned: true,
      version: version,
    );
  }

  static String appendCacheBuster(String url, {int? version}) {
    final trimmed = url.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('data:') ||
        isLocalFilePath(trimmed)) {
      return trimmed;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return trimmed;
    }
    final qp = Map<String, String>.from(uri.queryParameters);
    qp['v'] = (version ?? _cacheVersion).toString();
    return uri.replace(queryParameters: qp).toString();
  }

  static String stripCacheBuster(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty || trimmed.startsWith('data:') || !trimmed.contains('v=')) {
      return trimmed;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.queryParameters.containsKey('v')) {
      return trimmed;
    }
    final qp = Map<String, String>.from(uri.queryParameters)..remove('v');
    return Uri(
      scheme: uri.hasScheme ? uri.scheme : null,
      userInfo: uri.userInfo.isNotEmpty ? uri.userInfo : null,
      host: uri.hasAuthority ? uri.host : null,
      port: uri.hasPort ? uri.port : null,
      path: uri.path,
      queryParameters: qp.isEmpty ? null : qp,
      fragment: uri.hasFragment ? uri.fragment : null,
    ).toString();
  }

  static String resolve(
    String? value, {
    required String type,
    String? fallback = '',
    bool versioned = false,
    int? version,
  }) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty || raw.toLowerCase() == 'null' || raw.toLowerCase() == 'undefined') return fallback ?? '';
    if (raw.startsWith('data:')) return raw;
<<<<<<< HEAD
    if (isLocalFilePath(raw)) return raw;
=======
    if (raw.startsWith('file://')) return raw;
    if (raw.startsWith('//')) return 'https:$raw';
    if (raw.startsWith('/') && !_isServerRelativeUploadPath(raw)) return raw;
>>>>>>> 249eb8c (Fix UploadUrlResolver leading slash, template thumbnails, and Customize preview)

    String resolved;
    final absolute = Uri.tryParse(raw);
    if (absolute != null && absolute.hasScheme) {
      if (absolute.scheme == 'http' || absolute.scheme == 'https') {
        final normalized = _normalizePath(absolute.path);
        if (normalized.isEmpty) {
          resolved = raw;
        } else if (_isSharedUploadsPath(normalized)) {
          resolved = _buildSharedUploadsUrl(normalized);
        } else if (normalized.startsWith('uploads/')) {
          resolved = '${_trimTrailing(ApiConfig.publicWebBaseUrl)}/$normalized';
        } else {
          resolved = raw;
        }
      } else if (absolute.scheme == 'file') {
        resolved = raw;
      } else {
        resolved = raw;
      }
    } else {
      final cleanRaw = raw.split('?').first;
      final normalized = _normalizePath(cleanRaw);
      if (normalized.isEmpty) {
        resolved = fallback ?? '';
      } else if (_isSharedUploadsPath(normalized)) {
        resolved = _buildSharedUploadsUrl(normalized);
      } else if (normalized.startsWith('uploads/')) {
        resolved = '${_trimTrailing(ApiConfig.publicWebBaseUrl)}/$normalized';
      } else if (normalized.contains('/')) {
        resolved = _buildSharedUploadsUrl(normalized);
      } else if (type == 'logo') {
        resolved = _buildSharedUploadsUrl(
          '$_sharedUploadsDir/users/logo/$normalized',
        );
      } else if (type == 'card-bg' || type == 'background' || type == 'bg') {
        resolved = _buildSharedUploadsUrl(
          '$_sharedUploadsDir/card-bg/$normalized',
        );
      } else if (type == 'template') {
        resolved = _buildSharedUploadsUrl(
          '$_sharedUploadsDir/templates/thumbnails/$normalized',
        );
      } else if (type == 'gallery') {
        resolved = _buildSharedUploadsUrl(
          '$_sharedUploadsDir/users/gallery/$normalized',
        );
      } else {
        resolved = _buildSharedUploadsUrl(
          '$_sharedUploadsDir/users/profile/$normalized',
        );
      }
    }

    if (versioned) {
      return appendCacheBuster(resolved, version: version);
    }
    return resolved;
  }

  static String _normalizePath(String value) {
    final normalized = value.replaceAll('\\', '/').trim();
    final sharedIndex = normalized.indexOf('$_sharedUploadsDir/');
    if (sharedIndex >= 0) {
      return normalized.substring(sharedIndex).replaceFirst(RegExp(r'^/+'), '');
    }
    final uploadsIndex = normalized.indexOf('uploads/');
    if (uploadsIndex >= 0) {
      return normalized
          .substring(uploadsIndex)
          .replaceFirst(RegExp(r'^/+'), '');
    }
    return normalized.replaceFirst(RegExp(r'^/+'), '');
  }

  static bool _isSharedUploadsPath(String value) {
    final normalized = value.replaceFirst(RegExp(r'^/+'), '').toLowerCase();
    if (normalized.startsWith('$_sharedUploadsDir/')) return true;
    final firstSegment = normalized.split('/').first;
    return _sharedTopLevelDirs.contains(firstSegment);
  }

  static String _buildSharedUploadsUrl(String value) {
    var normalized = value.replaceFirst(RegExp(r'^/+'), '');
    if (normalized.toLowerCase().startsWith('$_sharedUploadsDir/')) {
      normalized = normalized.substring(_sharedUploadsDir.length + 1);
    }
    return '${_trimTrailing(ApiConfig.sharedUploadsUrl)}/$normalized';
  }

  static String _trimTrailing(String value) =>
      value.replaceFirst(RegExp(r'/+$'), '');
}
