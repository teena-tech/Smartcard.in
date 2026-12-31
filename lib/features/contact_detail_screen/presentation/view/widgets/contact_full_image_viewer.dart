import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/utils/safe_base64.dart';
import 'package:smartcard_flutter/core/utils/upload_url_resolver.dart';

/// Reusable full-screen pinch-to-zoom image dialog & image resolver
/// extracted from ContactDetailScreen.
class ContactFullImageViewer {
  const ContactFullImageViewer._();

  static void showFullImageDialog(
    BuildContext context,
    String? imageSource,
    String contactName,
    String initial, {
    String? heroTag,
  }) {
    if (imageSource == null || imageSource.trim().isEmpty) return;

    final imageWidget = buildFullImageWidget(imageSource, initial);

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      barrierDismissible: true,
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.zero,
          child: GestureDetector(
            onTap: () => Navigator.of(ctx).pop(),
            child: SizedBox(
              width: double.infinity,
              height: double.infinity,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  InteractiveViewer(
                    panEnabled: true,
                    minScale: 0.8,
                    maxScale: 5.0,
                    child: Center(child: imageWidget),
                  ),
                  Positioned(
                    top: 48,
                    right: 20,
                    child: GestureDetector(
                      onTap: () => Navigator.of(ctx).pop(),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white24),
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 48,
                    left: 20,
                    right: 20,
                    child: Text(
                      contactName,
                      textAlign: TextAlign.center,
                      style: AppFonts.poppins(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        shadows: [
                          const Shadow(color: Colors.black87, blurRadius: 8),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget buildFullImageWidget(String? avatarSource, String initial) {
    if (avatarSource == null || avatarSource.trim().isEmpty) {
      return buildFallbackInitial(initial);
    }

    final String resolvedSource = (!kIsWeb && File(avatarSource).existsSync()) ||
            avatarSource.startsWith('data:') ||
            avatarSource.startsWith('http://') ||
            avatarSource.startsWith('https://')
        ? avatarSource
        : UploadUrlResolver.resolve(avatarSource, type: 'profile');

    if (resolvedSource.startsWith('data:image') ||
        resolvedSource.startsWith('data:')) {
      final base64Bytes = safeBase64Decode(avatarSource);
      if (base64Bytes != null) {
        return Image.memory(
          base64Bytes,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          isAntiAlias: true,
          gaplessPlayback: true,
          errorBuilder: (c, e, s) => buildFallbackInitial(initial),
        );
      }
      return buildFallbackInitial(initial);
    } else if (resolvedSource.startsWith('http://') ||
        resolvedSource.startsWith('https://')) {
      return CachedNetworkImage(
        imageUrl: resolvedSource,
        cacheKey: resolvedSource.split('?').first,
        useOldImageOnUrlChange: true,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        placeholder: (context, url) => const Center(
          child: CircularProgressIndicator(color: AppColors.primaryRed),
        ),
        errorWidget: (c, url, err) => buildFallbackInitial(initial),
      );
    } else if (!kIsWeb) {
      try {
        final file = File(resolvedSource);
        if (file.existsSync()) {
          return Image.file(
            file,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            isAntiAlias: true,
            gaplessPlayback: true,
            errorBuilder: (c, e, s) => buildFallbackInitial(initial),
          );
        }
        return buildFallbackInitial(initial);
      } catch (_) {
        return buildFallbackInitial(initial);
      }
    }
    return buildFallbackInitial(initial);
  }

  static Widget buildFallbackInitial(String initial) {
    return Container(
      width: 320,
      height: 320,
      color: const Color(0xFFFEE2E2),
      alignment: Alignment.center,
      child: Text(
        initial.isNotEmpty ? initial[0].toUpperCase() : '?',
        style: AppFonts.poppins(
          color: const Color(0xFFE53935),
          fontSize: 72,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
