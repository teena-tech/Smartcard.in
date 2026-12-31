import 'package:smartcard_flutter/core/services/api_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/contact_model.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/core/services/vcard_photo_service.dart';
import 'package:smartcard_flutter/core/utils/file_downloader.dart';
import 'package:smartcard_flutter/core/utils/upload_url_resolver.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';
import 'package:smartcard_flutter/core/utils/responsive.dart';
import 'package:smartcard_flutter/core/widgets/carousel_dot_indicator.dart';
import 'package:smartcard_flutter/features/my_cards_screen/presentation/view/widgets/common_drawer.dart';
import 'package:smartcard_flutter/core/widgets/master_app_bar.dart';
import 'package:smartcard_flutter/core/widgets/smart_media_image.dart';

/// Simple QR card viewer — manual swipe only, zero auto-scroll by design.
///
/// Uses [Selector] so it only rebuilds when [CardViewModel.cards] changes.
/// Changes to [CardViewModel.currentIndex] (driven by the home auto-carousel)
/// are completely ignored, so nothing on this screen ever moves on its own.
class MyCardsScreen extends ConsumerStatefulWidget {
  final bool isStandalone;
  const MyCardsScreen({super.key, this.isStandalone = true});

  /// Formats the Contact QR clipboard text per user's required professional format:
  /// Hello, here are my contact details:
  ///
  /// Name
  /// Designation | Company
  /// 📞 Phone
  ///
  /// Looking forward to connecting with you!
  static String buildContactCopyText({
    required String name,
    required String designation,
    required String company,
    required String phone,
    required String cardUrl,
    BusinessLocationData? businessLocation,
  }) {
    final cleanName = name.trim();
    final cleanDesignation = designation.trim();
    final cleanCompany =
        company.trim().toLowerCase() == 'null' ? '' : company.trim();
    final cleanPhone = phone.trim();

    final buffer = StringBuffer();
    buffer.writeln('Hello, here are my contact details:\n');

    if (cleanName.isNotEmpty) {
      buffer.writeln(cleanName);
    }

    final subtitleParts = <String>[
      if (cleanDesignation.isNotEmpty) cleanDesignation,
      if (cleanCompany.isNotEmpty) cleanCompany,
    ];
    if (subtitleParts.isNotEmpty) {
      buffer.writeln(subtitleParts.join(' | '));
    }

    if (cleanPhone.isNotEmpty) {
      buffer.writeln('📞 $cleanPhone');
    }

    if (businessLocation != null) {
      buffer.writeln('📍 ${businessLocation.summaryDisplay}');
    }

    buffer.writeln('\nLooking forward to connecting with you!');
    return buffer.toString().trim();
  }

  static String buildWebShareText(
    String cardUrl, {
    BusinessLocationData? businessLocation,
  }) {
    final cleanUrl = cardUrl.trim();
    if (businessLocation == null) return cleanUrl;
    return '$cleanUrl\n📍 ${businessLocation.summaryDisplay}';
  }

  @override
  ConsumerState<MyCardsScreen> createState() => _MyCardsScreenState();
}

class _MyCardsScreenState extends ConsumerState<MyCardsScreen> {
  final Map<int, GlobalKey> _contactQrKeys = {};
  final Map<int, GlobalKey> _webQrKeys = {};
  late final PageController _loopController;
  late final PageController _singleController;

  /// Local page index — driven only by user's own swipe or dot tap.
  int _page = 0;

  /// Virtual page multiplier for infinite manual loop effect.
  static const int _kMultiplier = 10000;
  static const int _kBasePage = _kMultiplier ~/ 2;

  @override
  void initState() {
    super.initState();
    // Start in the middle of the virtual list for infinite manual loop in both directions.
    _loopController = PageController(initialPage: _kBasePage);
    _singleController = PageController(initialPage: 0);
    _page = 0;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final msgVm = ref.read(messageViewModelProvider.notifier);
      if (msgVm.messages.isEmpty && !msgVm.isLoading) {
        msgVm.loadMessages();
      }
    });
  }

  @override
  void dispose() {
    _loopController.dispose();
    _singleController.dispose();
    super.dispose();
  }

  int _realIndexForVirtual(int virtual, int count) {
    if (count <= 1) return 0;
    final delta = virtual - _kBasePage;
    return ((delta % count) + count) % count;
  }

  void _animateToCard(int targetIndex, int count) {
    if (count <= 1 || !_loopController.hasClients) return;
    final currentVirtual = _loopController.page?.round() ?? (_kBasePage + _page);
    final currentReal = _realIndexForVirtual(currentVirtual, count);
    if (currentReal == targetIndex) return;
    var delta = targetIndex - currentReal;
    if (delta.abs() > count / 2) {
      delta = delta > 0 ? delta - count : delta + count;
    }
    _loopController.animateToPage(
      currentVirtual + delta,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  GlobalKey _getContactQrKey(int index) =>
      _contactQrKeys.putIfAbsent(index, () => GlobalKey());
  GlobalKey _getWebQrKey(int index) =>
      _webQrKeys.putIfAbsent(index, () => GlobalKey());

  // ─── Actions ────────────────────────────────────────────────────────────────

  void _showSuspendedSnackBar(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
        content: Text(
          message,
          style: AppFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  void _copyLink(CardModel card) {
    if (card.isSuspended) {
      _showSuspendedSnackBar('Card is suspended. Unsuspend in Manage Cards to copy link.');
      return;
    }
    HapticFeedback.lightImpact();
    final url = card.qrData;
    Clipboard.setData(ClipboardData(text: url));
    _showCopiedWithDeleteSnackBar(context, 'Link copied!');
  }

  /// Clears the system clipboard and displays a confirmation floating bar.
  static Future<void> _clearClipboardAndNotify(BuildContext context) async {
    HapticFeedback.lightImpact();
    await Clipboard.setData(const ClipboardData(text: ''));
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF1F2430),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        content: Row(
          children: [
            const Icon(Icons.delete_sweep_rounded, color: Colors.redAccent, size: 20),
            const SizedBox(width: 10),
            Text(
              'Clipboard cleared!',
              style: AppFonts.poppins(
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void _showCopiedWithDeleteSnackBar(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF1F2430),
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: AppFonts.poppins(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => _clearClipboardAndNotify(context),
              style: TextButton.styleFrom(
                foregroundColor: Colors.redAccent,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: Colors.redAccent.withValues(alpha: 0.14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: Text(
                'Delete',
                style: AppFonts.poppins(fontWeight: FontWeight.bold, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static bool _isValidStr(String? val) =>
      val != null &&
      val.trim().isNotEmpty &&
      val.trim().toLowerCase() != 'null' &&
      val.trim().toLowerCase() != 'undefined';

  static String _extractPrimaryPhone(CardModel card, {UserModel? user}) {
    final candidates = <String>[
      card.phone,
      if (card.isPrimary && user?.phone != null) user!.phone!,
      if (user?.phone != null) user!.phone!,
    ];
    for (final raw in candidates) {
      if (!_isValidStr(raw)) continue;
      final cleaned = raw.replaceAll(RegExp(r'[\[\]"]'), '');
      final tokens = cleaned
          .split(RegExp(r'[\n/,;]'))
          .map((e) => e.trim())
          .where((e) => _isValidStr(e))
          .toList();
      if (tokens.isNotEmpty) {
        return tokens.first;
      }
    }
    return '';
  }

  static String _resolveDesignation(CardModel card, {UserModel? user}) {
    if (_isValidStr(card.designation)) return card.designation!.trim();
    if (card.isPrimary && _isValidStr(user?.profession)) {
      return user!.profession!.trim();
    }
    return '';
  }

  static String? _resolveProfileImage(
    CardModel card,
    List<CardModel> allCards, {
    UserModel? user,
  }) {
    if (_isValidStr(card.profileImageName)) return card.profileImageName!.trim();
    if (card.isPrimary && _isValidStr(user?.profileImage)) {
      return user!.profileImage!.trim();
    }
    for (final c in allCards) {
      if (_isValidStr(c.profileImageName)) return c.profileImageName!.trim();
    }
    if (_isValidStr(user?.profileImage)) return user!.profileImage!.trim();
    return null;
  }

  Rect? _getShareOriginRect() {
    final box = context.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      return box.localToGlobal(Offset.zero) & box.size;
    }
    return null;
  }

  static BusinessLocationData? _resolveBusinessLocation(
    CardModel card, {
    UserModel? user,
  }) {
    return card.businessLocation ??
        (card.isPrimary ? user?.businessLocation : null);
  }

  static ContactModel _buildShareContactModel(
    CardModel card, {
    required String primaryPhone,
    required String designation,
    String? profileImageUrl,
    BusinessLocationData? businessLocation,
  }) {
    return ContactModel(
      name: card.name,
      jobTitle: designation,
      company: card.companyName,
      phone: primaryPhone,
      email: card.email ?? '',
      website: card.qrData,
      address: businessLocation?.summaryDisplay,
      latitude: businessLocation?.latitude,
      longitude: businessLocation?.longitude,
      profileImageName: profileImageUrl,
    );
  }

  static String _buildContactQrVCard(
    CardModel card, {
    required String primaryPhone,
    required String designation,
    String? profileImageUrl,
    BusinessLocationData? businessLocation,
  }) {
    return _buildShareContactModel(
      card,
      primaryPhone: primaryPhone,
      designation: designation,
      profileImageUrl: null,
      businessLocation: businessLocation,
    ).toVCard(includePhotoUri: false, inlinePhotoBase64: null);
  }

  Future<void> _shareContactVCard(
    CardModel card, {
    required String primaryPhone,
    required String designation,
    String? profileImageUrl,
    BusinessLocationData? businessLocation,
  }) async {
    if (card.isSuspended) {
      _showSuspendedSnackBar('Card is suspended. Unsuspend in Manage Cards to share.');
      return;
    }
    try {
      final originRect = _getShareOriginRect();
      final displayName = card.name.trim().isNotEmpty
          ? card.name.trim()
          : card.companyName.trim();
      final shareText = MyCardsScreen.buildContactCopyText(
        name: displayName,
        designation: designation,
        company: card.companyName,
        phone: primaryPhone,
        cardUrl: card.qrData,
        businessLocation: businessLocation,
      );

      // ignore: deprecated_member_use
      await Share.share(
        shareText,
        subject: '$displayName - Contact Details',
        sharePositionOrigin: originRect,
      );

      if (!mounted) return;
      final profileVm = ref.read(profileViewModelProvider.notifier);
      final targetUserId = profileVm.user?.id ?? card.accountUserId.toString();
      profileVm.incrementShareCount(targetUserId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to share contact: $e')),
      );
    }
  }

  void _shareWebLink(
    CardModel card, {
    BusinessLocationData? businessLocation,
  }) {
    if (card.isSuspended) {
      _showSuspendedSnackBar('Card is suspended. Unsuspend in Manage Cards to share.');
      return;
    }
    final shareText = MyCardsScreen.buildWebShareText(
      card.qrData,
      businessLocation: businessLocation,
    );
    // ignore: deprecated_member_use
    Share.share(shareText);
    final profileVm = ref.read(profileViewModelProvider.notifier);
    final targetUserId = profileVm.user?.id ?? card.accountUserId.toString();
    profileVm.incrementShareCount(targetUserId);
  }

  Future<void> _downloadPng(
    GlobalKey key,
    CardModel card, {
    required String qrContent,
    required String suffix,
  }) async {
    if (card.isSuspended) {
      _showSuspendedSnackBar('Card is suspended. Unsuspend in Manage Cards to download PNG.');
      return;
    }
    try {
      Uint8List? bytes;
      final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary != null) {
        try {
          final image = await boundary.toImage(pixelRatio: 3.0);
          final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
          if (byteData != null) {
            bytes = byteData.buffer.asUint8List();
          }
        } catch (_) {}
      }

      if (bytes == null) {
        final painter = QrPainter(
          data: qrContent,
          version: QrVersions.auto,
          errorCorrectionLevel: QrErrorCorrectLevel.M,
          eyeStyle: const QrEyeStyle(
            eyeShape: QrEyeShape.square,
            color: Color(0xFF20263A),
          ),
          dataModuleStyle: const QrDataModuleStyle(
            dataModuleShape: QrDataModuleShape.square,
            color: Color(0xFF20263A),
          ),
        );
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        const qrSize = 1024.0;
        canvas.drawRect(
          const ui.Rect.fromLTWH(0, 0, qrSize, qrSize),
          ui.Paint()..color = Colors.white,
        );
        painter.paint(canvas, const ui.Size(qrSize, qrSize));
        final qrImage = await recorder.endRecording().toImage(1024, 1024);
        final picData = await qrImage.toByteData(format: ui.ImageByteFormat.png);
        if (picData != null) {
          bytes = picData.buffer.asUint8List();
        }
      }

      if (bytes == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not generate QR code PNG image.')),
        );
        return;
      }

      final cleanName = (card.companyName.isNotEmpty ? card.companyName : card.name)
          .replaceAll(RegExp(r'[^\w\.-]'), '_');
      final fileName = '${cleanName}_${suffix}_QR.png';

      await saveFileToDevice(fileName, bytes);

      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF16A34A),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 2500),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Download successfully',
                  style: AppFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.all(16),
          content: Text('PNG download error: $e'),
        ),
      );
    }
  }

  Future<void> _downloadSvg(
    String qrContent,
    CardModel card, {
    required String suffix,
  }) async {
    if (card.isSuspended) {
      _showSuspendedSnackBar('Card is suspended. Unsuspend in Manage Cards to download SVG.');
      return;
    }
    try {
      var result = QrValidator.validate(
        data: qrContent,
        version: QrVersions.auto,
        errorCorrectionLevel: QrErrorCorrectLevel.M,
      );
      if (result.status != QrValidationStatus.valid) {
        result = QrValidator.validate(
          data: qrContent,
          version: QrVersions.auto,
          errorCorrectionLevel: QrErrorCorrectLevel.L,
        );
      }
      if (result.status != QrValidationStatus.valid || result.qrCode == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not generate SVG QR code.')),
        );
        return;
      }
      final qr = QrImage(result.qrCode!);
      final n = qr.moduleCount;
      final buf = StringBuffer()
        ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
        ..writeln('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $n $n">')
        ..writeln('<rect width="100%" height="100%" fill="#ffffff"/>');
      for (var x = 0; x < n; x++) {
        for (var y = 0; y < n; y++) {
          if (qr.isDark(y, x)) {
            buf.writeln('<rect x="$x" y="$y" width="1" height="1" fill="#20263A"/>');
          }
        }
      }
      buf.writeln('</svg>');

      final cleanName = (card.companyName.isNotEmpty ? card.companyName : card.name)
          .replaceAll(RegExp(r'[^\w\.-]'), '_');
      final fileName = '${cleanName}_${suffix}_QR.svg';

      await saveFileToDevice(
        fileName,
        Uint8List.fromList(utf8.encode(buf.toString())),
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF16A34A),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 2500),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Download successfully',
                  style: AppFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.all(16),
          content: Text('SVG download error: $e'),
        ),
      );
    }
  }

  // ─── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final colors = ref.watch(themeViewModelProvider).colors;
    final user = ref.watch(profileViewModelProvider.select((vm) => vm.user));

    final cards = ref.watch(cardViewModelProvider.select((state) => state.cards));
    if (cards.isEmpty) {
      return _wrap(
        child: Center(
          child: Text('No cards available.',
              style: AppFonts.poppins(color: colors.muted)),
        ),
        colors: colors,
      );
    }

        // Clamp page in case cards shrink
        if (_page >= cards.length) {
          _page = cards.length - 1;
        }
        final activeController = cards.length > 1 ? _loopController : _singleController;

        final body = Column(
          children: [
            Builder(
              builder: (context) => SizedBox(height: MediaQuery.paddingOf(context).top + 4),
            ),
            // ── Swipeable card area (manual horizontal loop only, no auto-scroll) ──
            Expanded(
              child: PageView.builder(
                key: ValueKey('share_pv_${cards.length > 1 ? 'loop' : 'single'}'),
                controller: activeController,
                physics: const PageScrollPhysics(),
                itemCount: cards.length > 1 ? _kMultiplier : 1,
                onPageChanged: (virtual) => setState(
                  () => _page = _realIndexForVirtual(virtual, cards.length),
                ),
                itemBuilder: (_, virtual) {
                  final i = _realIndexForVirtual(virtual, cards.length);
                  final card = cards[i];
                  final contactKey = _getContactQrKey(virtual);
                  final webKey = _getWebQrKey(virtual);
                  final primaryPhone = _extractPrimaryPhone(card, user: user);
                  final designation = _resolveDesignation(card, user: user);
                  final profileImageUrl = _resolveProfileImage(card, cards, user: user);
                  final businessLocation = _resolveBusinessLocation(card, user: user);

                  final vCardData = _buildContactQrVCard(
                    card,
                    primaryPhone: primaryPhone,
                    designation: designation,
                    profileImageUrl: profileImageUrl,
                    businessLocation: businessLocation,
                  );

                  final qrPage = _CardQrPage(
                    key: ValueKey('card_${virtual}_$i'),
                    card: card,
                    primaryPhone: primaryPhone,
                    designation: designation,
                    profileImageUrl: profileImageUrl,
                    businessLocation: businessLocation,
                    contactQrKey: contactKey,
                    webQrKey: webKey,
                    colors: colors,
                    onCopy: () => _copyLink(card),
                    onShareContact: () => _shareContactVCard(
                      card,
                      primaryPhone: primaryPhone,
                      designation: designation,
                      profileImageUrl: profileImageUrl,
                      businessLocation: businessLocation,
                    ),
                    onShareWeb: () => _shareWebLink(
                      card,
                      businessLocation: businessLocation,
                    ),
                    onDownloadContactPng: () => _downloadPng(contactKey, card, qrContent: vCardData, suffix: 'Contact'),
                    onDownloadContactSvg: () => _downloadSvg(vCardData, card, suffix: 'Contact'),
                    onDownloadWebPng: () => _downloadPng(webKey, card, qrContent: card.qrData, suffix: 'Web'),
                    onDownloadWebSvg: () => _downloadSvg(card.qrData, card, suffix: 'Web'),
                  );

                  if (cards.length <= 1) return qrPage;

                  return AnimatedBuilder(
                    animation: activeController,
                    child: qrPage,
                    builder: (context, child) {
                      double pageOffset = 0.0;
                      if (activeController.position.haveDimensions) {
                        final currentPage =
                            activeController.page ?? activeController.initialPage.toDouble();
                        pageOffset = (virtual - currentPage).clamp(-1.0, 1.0);
                      }
                      final angleY = pageOffset * 0.48;
                      final scale = 1.0 - 0.12 * pageOffset.abs();
                      final matrix = Matrix4.identity()
                        ..setEntry(3, 2, 0.0018)
                        ..rotateY(angleY);
                      return Transform.scale(
                        scale: scale,
                        child: Transform(
                          alignment: Alignment.center,
                          transform: matrix,
                          child: child,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            if (cards.isNotEmpty)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 8),
                  child: CarouselDotIndicator(
                    count: cards.length,
                    currentIndex: _page,
                    onDotTap: (index) => _animateToCard(index, cards.length),
                  ),
                ),
              ),
          ],
        );

    return _wrap(child: body, colors: colors);
  }

  Widget _wrap({required Widget child, required AppColors colors}) {
    final decoratedChild = Container(
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/login.png'),
          fit: BoxFit.cover,
        ),
      ),
      child: child,
    );
    if (widget.isStandalone) {
      return Scaffold(
        extendBodyBehindAppBar: true,
        backgroundColor: Colors.transparent,
        drawer: const CommonDrawer(currentRoute: 'My Cards'),
        appBar: const MasterAppBar(
          titleText: 'SHARE CARD',
          style: MasterHeaderStyle.gradient,
        ),
        body: decoratedChild,
      );
    }
    return decoratedChild;
  }
}

// ─── Single card + QR page (extracted widget for clarity) ───────────────────

class _CardQrPage extends ConsumerStatefulWidget {
  final CardModel card;
  final String primaryPhone;
  final String designation;
  final String? profileImageUrl;
  final BusinessLocationData? businessLocation;
  final GlobalKey contactQrKey;
  final GlobalKey webQrKey;
  final AppColors colors;
  final VoidCallback onCopy;
  final VoidCallback onShareContact;
  final VoidCallback onShareWeb;
  final VoidCallback onDownloadContactPng;
  final VoidCallback onDownloadContactSvg;
  final VoidCallback onDownloadWebPng;
  final VoidCallback onDownloadWebSvg;

  const _CardQrPage({
    super.key,
    required this.card,
    required this.primaryPhone,
    required this.designation,
    this.profileImageUrl,
    this.businessLocation,
    required this.contactQrKey,
    required this.webQrKey,
    required this.colors,
    required this.onCopy,
    required this.onShareContact,
    required this.onShareWeb,
    required this.onDownloadContactPng,
    required this.onDownloadContactSvg,
    required this.onDownloadWebPng,
    required this.onDownloadWebSvg,
  });

  @override
  ConsumerState<_CardQrPage> createState() => _CardQrPageState();
}

class _CardQrPageState extends ConsumerState<_CardQrPage> with TickerProviderStateMixin {
  AnimationController? _flipAnimController;
  AnimationController get _flipController {
    if (_flipAnimController == null) {
      final ctrl = AnimationController.unbounded(
        vsync: this,
        value: 0.0,
      );
      ctrl.addListener(_onFlipTick);
      _flipAnimController = ctrl;
    }
    return _flipAnimController!;
  }

  AnimationController? _dotSpinController;
  AnimationController get _dotSpin => _dotSpinController ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1800),
      )..repeat();

  bool _wasContactFace = true;
  bool _showCopyDelete = false;
  double _dragStartTurns = 0.0;
  Timer? _scrollSnapTimer;
  Timer? _copyDeleteTimer;

  void _prewarmVcfPhoto() {
    // Keep QR lean and fast-scannable (~57x57 modules), while pre-warming
    // the 256px JPEG Base64 photo so tapping Share (.vcf) is instantaneous.
    unawaited(VCardPhotoService.getVcfPhotoBase64(widget.profileImageUrl));
  }

  @override
  void initState() {
    super.initState();
    _flipController;
    _dotSpin;
    _prewarmVcfPhoto();
  }

  @override
  void didUpdateWidget(covariant _CardQrPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profileImageUrl != widget.profileImageUrl) {
      _prewarmVcfPhoto();
    }
  }

  @override
  void dispose() {
    _scrollSnapTimer?.cancel();
    _copyDeleteTimer?.cancel();
    _flipAnimController?.removeListener(_onFlipTick);
    _flipAnimController?.dispose();
    _dotSpinController?.dispose();
    super.dispose();
  }

  bool _isContactForValue(double v) {
    final phase = ((v % 2.0) + 2.0) % 2.0;
    return phase < 0.5 || phase >= 1.5;
  }

  void _onFlipTick() {
    final isNowContact = _isContactForValue(_flipController.value);
    if (isNowContact != _wasContactFace) {
      _wasContactFace = isNowContact;
      _triggerHapticVibration();
    }
  }

  /// Continuous C1-smooth [0..1] cosine pulse with zero pause at loop boundaries.
  double _continuousPulse(double t) => 0.5 - 0.5 * math.cos(t * 2 * math.pi);

  void _triggerHapticVibration() {
    if (Platform.isAndroid) {
      HapticFeedback.vibrate();
    } else {
      HapticFeedback.mediumImpact();
    }
  }

  void _animateToMode(int targetMode) {
    final nearest = _flipController.value.roundToDouble();
    final isCurrentlyContact = nearest.round().isEven;
    if ((targetMode == 0) == isCurrentlyContact) {
      if ((_flipController.value - nearest).abs() < 0.001) return;
      _flipController.animateTo(
        nearest,
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    final target = targetMode == 1 ? nearest + 1.0 : nearest - 1.0;
    _flipController.animateTo(
      target,
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeInOutSine,
    );
  }

  void _onVerticalDragStart(DragStartDetails details) {
    _scrollSnapTimer?.cancel();
    _flipController.stop();
    _dragStartTurns = _flipController.value.roundToDouble();
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    _flipController.value += -details.delta.dy / 185.0;
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    final vy = details.primaryVelocity ?? 0.0;
    final current = _flipController.value;
    final double target;
    if (vy < -150) {
      target = current > _dragStartTurns + 0.05
          ? current.ceilToDouble()
          : _dragStartTurns + 1.0;
    } else if (vy > 150) {
      target = current < _dragStartTurns - 0.05
          ? current.floorToDouble()
          : _dragStartTurns - 1.0;
    } else {
      final delta = current - _dragStartTurns;
      if (delta.abs() >= 0.5) {
        target = current.roundToDouble();
      } else if (delta >= 0.18) {
        target = _dragStartTurns + 1.0;
      } else if (delta <= -0.18) {
        target = _dragStartTurns - 1.0;
      } else {
        target = _dragStartTurns;
      }
    }
    _flipController.animateTo(
      target,
      duration: const Duration(milliseconds: 440),
      curve: Curves.easeOutCubic,
    );
  }

  void _onVerticalDragCancel() {
    _flipController.animateTo(
      _flipController.value.roundToDouble(),
      duration: const Duration(milliseconds: 440),
      curve: Curves.easeOutCubic,
    );
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
      _scrollSnapTimer?.cancel();
      _flipController.stop();
      _flipController.value += event.scrollDelta.dy / 160.0;
      _scrollSnapTimer = Timer(const Duration(milliseconds: 160), () {
        if (!mounted) return;
        _flipController.animateTo(
          _flipController.value.roundToDouble(),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  void _activateCopyDelete() {
    _copyDeleteTimer?.cancel();
    if (!_showCopyDelete) {
      setState(() => _showCopyDelete = true);
    }
    _copyDeleteTimer = Timer(const Duration(seconds: 8), () {
      if (!mounted) return;
      setState(() => _showCopyDelete = false);
    });
  }

  Future<void> _clearCopiedFromBox() async {
    _copyDeleteTimer?.cancel();
    if (_showCopyDelete) {
      setState(() => _showCopyDelete = false);
    }
    await _MyCardsScreenState._clearClipboardAndNotify(context);
  }

  void _handleCopy(bool isContact) {
    if (widget.card.isSuspended) return;
    if (isContact) {
      _copyContactDetails();
    } else {
      widget.onCopy();
      _activateCopyDelete();
    }
  }

  void _copyContactDetails() {
    final card = widget.card;
    if (card.isSuspended) return;
    HapticFeedback.lightImpact();

    final displayName = card.name.trim().isNotEmpty
        ? card.name.trim()
        : card.companyName.trim();
    final formatted = MyCardsScreen.buildContactCopyText(
      name: displayName,
      designation: widget.designation,
      company: card.companyName,
      phone: widget.primaryPhone,
      cardUrl: card.qrData,
      businessLocation: widget.businessLocation,
    );

    Clipboard.setData(ClipboardData(text: formatted));
    _activateCopyDelete();
    _MyCardsScreenState._showCopiedWithDeleteSnackBar(
      context,
      'Contact details copied!',
    );
  }

  Widget _buildQrCard({
    required GlobalKey qrKey,
    required String qrData,
    required bool isSuspended,
    required bool isContact,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            key: qrKey,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: isSuspended ? 14 : 0,
                sigmaY: isSuspended ? 14 : 0,
              ),
              child: Container(
                color: Colors.white,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    QrImageView(
                      data: qrData,
                      version: QrVersions.auto,
                      errorCorrectionLevel: QrErrorCorrectLevel.L,
                      size: 215,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: Color(0xFF20263A),
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: Color(0xFF20263A),
                      ),
                      backgroundColor: Colors.white,
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDE8E8),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFFDC2626).withValues(alpha: 0.35),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        isContact ? 'Contact-QR' : 'Digital card',
                        style: AppFonts.poppins(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFDC2626),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (isSuspended)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_rounded, color: Colors.redAccent, size: 32),
                  const SizedBox(height: 6),
                  Text(
                    'CARD SUSPENDED',
                    style: AppFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      letterSpacing: 1.0,
                    ),
                  ),
                  Text(
                    'QR Unscannable',
                    style: AppFonts.poppins(
                      color: Colors.white54,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildIndicatorDot({
    required bool isActive,
    required double spinProgress,
    required double pulse,
    required VoidCallback onTap,
  }) {
    const bloodyRed = Color(0xFFC40000);
    final activeScale = 0.96 + 0.12 * pulse;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: isActive
                ? Stack(
                    alignment: Alignment.center,
                    children: [
                      Transform.scale(
                        scale: activeScale,
                        child: Container(
                          width: 19,
                          height: 19,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.transparent,
                            border: Border.all(
                              color: bloodyRed.withValues(alpha: 0.35),
                              width: 1.4,
                            ),
                          ),
                        ),
                      ),
                      Transform.scale(
                        scale: activeScale,
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: bloodyRed,
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFF1A1A)
                                    .withValues(alpha: 0.45 + 0.35 * pulse),
                                blurRadius: 6 + 4 * pulse,
                                spreadRadius: 0.8 * pulse,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                : Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.transparent,
                      border: Border.all(
                        color: const Color(0xFF949CA8).withValues(alpha: 0.85),
                        width: 1.4,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildVerticalReelsIndicators() {
    return AnimatedBuilder(
      animation: Listenable.merge([_flipController, _dotSpin]),
      builder: (context, _) {
        final isContact = _isContactForValue(_flipController.value);
        final spinProgress = _dotSpin.value;
        final pulse = _continuousPulse(spinProgress);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildIndicatorDot(
              isActive: isContact,
              spinProgress: spinProgress,
              pulse: pulse,
              onTap: () => _animateToMode(0),
            ),
            const SizedBox(height: 6),
            _buildIndicatorDot(
              isActive: !isContact,
              spinProgress: spinProgress,
              pulse: pulse,
              onTap: () => _animateToMode(1),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCompanyHeader(CardModel card, AppColors colors, bool isContact) {
    final avatarSync = ref.watch(avatarSyncProvider);
    final localLogoPath = avatarSync.localLogoPathsByCard[card.workProfileId];
    final logoVersion = avatarSync.logoVersionsByCard[card.workProfileId] ??
        avatarSync.profileImageVersion;
    final hasLocalLogo = localLogoPath != null && localLogoPath.isNotEmpty;

    final titleText = card.companyName.trim().isNotEmpty
        ? card.companyName.trim()
        : card.name.trim();
    final rawLogo = card.companyLogo?.trim() ?? '';
    final resolvedLogo = (rawLogo.isNotEmpty &&
            rawLogo.toLowerCase() != 'null' &&
            rawLogo.toLowerCase() != 'undefined')
        ? UploadUrlResolver.resolve(rawLogo, type: 'logo')
        : '';
    final hasLogo = resolvedLogo.isNotEmpty || hasLocalLogo;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          constraints: BoxConstraints(
            minWidth: 82,
            maxWidth: (MediaQuery.of(context).size.width - 24).clamp(82.0, double.infinity),
            minHeight: 82,
            maxHeight: 82,
          ),
          padding: hasLogo
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: hasLogo
                ? null
                : Border.all(
                    color: Colors.black.withValues(alpha: 0.12),
                    width: 1.0,
                  ),
          ),
          child: hasLogo
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SmartMediaImage(
                    imageUrl: rawLogo,
                    localFilePath: localLogoPath,
                    mediaType: 'logo',
                    imageVersion: logoVersion,
                    height: 82,
                    fit: BoxFit.contain,
                    errorBuilder: (_) => Center(
                      child: Text(
                        'company logo',
                        textAlign: TextAlign.center,
                        style: AppFonts.poppins(
                          fontSize: 10,
                          color: Colors.grey.shade600,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                )
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      'company logo',
                      textAlign: TextAlign.center,
                      style: AppFonts.poppins(
                        fontSize: 10,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 8),
        Text(
          titleText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: AppFonts.poppins(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1E293B),
            letterSpacing: 0.3,
          ),
        ),
      ],
    );
  }

  Widget _buildCardFace({
    required int mode,
    required String vCardData,
    required String contactLabel,
  }) {
    final card = widget.card;
    final colors = widget.colors;
    final isSuspended = card.isSuspended;
    final isContact = mode == 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isSuspended) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.redAccent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.circle, color: Colors.redAccent, size: 10),
                const SizedBox(width: 6),
                Text(
                  'Suspended',
                  style: AppFonts.poppins(
                    color: Colors.redAccent,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 1. Company Name on top + Company Logo box directly below
        _buildCompanyHeader(card, colors, isContact),
        const SizedBox(height: 16),

        // 2. QR Code Frame (with inline Contact QR / Web QR Code pill)
        _buildQrCard(
          qrKey: isContact ? widget.contactQrKey : widget.webQrKey,
          qrData: isContact ? vCardData : card.qrData,
          isSuspended: isSuspended,
          isContact: isContact,
        ),
        const SizedBox(height: 18),

        // 3. Pill down below QR code (with copy button)
        Opacity(
          opacity: isSuspended ? 0.5 : 1.0,
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                if (isContact) ...[
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(
                      Icons.badge_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      contactLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF1E293B),
                      ),
                    ),
                  ),
                ] else ...[
                  const Icon(
                    Icons.link_rounded,
                    size: 16,
                    color: Color(0xFFDC2626),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      card.qrData.trim().isNotEmpty
                          ? (card.qrData.trim().startsWith('http://')
                              ? card.qrData.trim().replaceFirst('http://', 'https://')
                              : (card.qrData.trim().startsWith('https://')
                                  ? card.qrData.trim()
                                  : 'https://${card.qrData.trim()}'))
                          : ApiConfig.publicWebBaseUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF1E293B),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                InkWell(
                  onTap: isSuspended ? null : () => _handleCopy(isContact),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      isSuspended ? Icons.block : Icons.copy_rounded,
                      size: 18,
                      color: isSuspended ? Colors.grey : const Color(0xFFDC2626),
                    ),
                  ),
                ),
                if (!isSuspended && _showCopyDelete) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: _clearCopiedFromBox,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFC40000).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: Color(0xFFC40000),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),

        // 4. Action buttons: Share, PNG, SVG
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _ActionBtn(
              icon: isSuspended ? Icons.block : Icons.share_rounded,
              label: 'Share',
              onTap: isContact ? widget.onShareContact : widget.onShareWeb,
              colors: colors,
              disabled: isSuspended,
            ),
            const SizedBox(width: 20),
            _ActionBtn(
              icon: isSuspended ? Icons.block : Icons.download_rounded,
              label: 'PNG',
              onTap: isContact ? widget.onDownloadContactPng : widget.onDownloadWebPng,
              colors: colors,
              disabled: isSuspended,
            ),
            const SizedBox(width: 20),
            _ActionBtn(
              customIcon: isSuspended
                  ? const Icon(Icons.block, color: Colors.grey, size: 22)
                  : Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: const Color(0xFF1E293B), width: 1.6),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'SVG',
                        style: AppFonts.poppins(
                          fontSize: 8,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF1E293B),
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
              label: 'SVG',
              onTap: isContact ? widget.onDownloadContactSvg : widget.onDownloadWebSvg,
              colors: colors,
              disabled: isSuspended,
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;

    final vCardData = _MyCardsScreenState._buildContactQrVCard(
      card,
      primaryPhone: widget.primaryPhone,
      designation: widget.designation,
      profileImageUrl: widget.profileImageUrl,
      businessLocation: widget.businessLocation,
    );

    final contactLabel = widget.primaryPhone.isNotEmpty
        ? 'Contact-QR • ${widget.primaryPhone}'
        : 'Contact-QR • ${card.name}';

    final contactFace = _buildCardFace(
      mode: 0,
      vCardData: vCardData,
      contactLabel: contactLabel,
    );
    final webFace = _buildCardFace(
      mode: 1,
      vCardData: vCardData,
      contactLabel: contactLabel,
    );

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerSignal: _onPointerSignal,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: _onVerticalDragStart,
        onVerticalDragUpdate: _onVerticalDragUpdate,
        onVerticalDragEnd: _onVerticalDragEnd,
        onVerticalDragCancel: _onVerticalDragCancel,
        child: Stack(
          children: [
            Center(
              child: ResponsiveCenter(
                maxWidth: 600,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: MediaQuery.of(context).size.width > 600
                        ? 600
                        : MediaQuery.of(context).size.width,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Continuous bidirectional 1:1 3D Up & Down X-Axis Rotation
                          AnimatedBuilder(
                            animation: _flipController,
                            builder: (context, _) {
                              final v = _flipController.value;
                              final phase = ((v % 2.0) + 2.0) % 2.0;
                              final isContact = phase < 0.5 || phase >= 1.5;
                              final double angleX;
                              if (phase < 0.5) {
                                angleX = -phase * math.pi;
                              } else if (phase < 1.5) {
                                angleX = (1.0 - phase) * math.pi;
                              } else {
                                angleX = (2.0 - phase) * math.pi;
                              }
                              final depthFactor =
                                  math.sin((phase % 1.0) * math.pi).abs();
                              final scale = 1.0 - 0.10 * depthFactor;
                              final matrix = Matrix4.identity()
                                ..setEntry(3, 2, 0.0017)
                                ..rotateX(angleX);

                              return Transform.scale(
                                scale: scale,
                                child: Transform(
                                  alignment: Alignment.center,
                                  transform: matrix,
                                  child: RepaintBoundary(
                                    child: isContact ? contactFace : webFace,
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Right side vertical reels indicator dots
            Positioned(
              right: 12,
              top: 0,
              bottom: 0,
              child: Center(
                child: _buildVerticalReelsIndicators(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionBtn extends ConsumerWidget {
  final IconData? icon;
  final Widget? customIcon;
  final String label;
  final VoidCallback onTap;
  final AppColors colors;
  final bool disabled;

  const _ActionBtn({
    this.icon,
    this.customIcon,
    required this.label,
    required this.onTap,
    required this.colors,
    this.disabled = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Opacity(
      opacity: disabled ? 0.45 : 1.0,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: disabled
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    onTap();
                  },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: customIcon ??
                  Icon(
                    icon ?? Icons.circle,
                    color: disabled ? Colors.grey : const Color(0xFF1E293B),
                    size: 22,
                  ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: AppFonts.poppins(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: disabled ? Colors.grey : const Color(0xFF1E293B),
            ),
          ),
        ],
      ),
    );
  }
}
