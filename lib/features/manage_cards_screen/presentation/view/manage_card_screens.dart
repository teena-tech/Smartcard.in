import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart'
    hide ImageSource;
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/core/utils/card_actions_helper.dart';
import 'package:smartcard_flutter/core/utils/upload_url_resolver.dart';
import 'package:smartcard_flutter/features/profile_screen/presentation/view/google_map_location_screen.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/widgets/manage_cards_header.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/widgets/card_professions_section.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/widgets/manage_cards_summary.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/widgets/manage_cards_edit_sheet.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/widgets/manage_cards_video_widget.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/widgets/image_confirm_sheet.dart';
import 'package:smartcard_flutter/core/widgets/image_cropper_widget.dart';
import 'package:smartcard_flutter/core/widgets/global_bottom_nav.dart';
import 'package:smartcard_flutter/core/widgets/lottie_loader.dart';
import 'package:smartcard_flutter/core/widgets/smart_media_image.dart';
import 'package:smartcard_flutter/core/widgets/whatsapp_logo_icon.dart';

class ManageCardsScreen extends ConsumerStatefulWidget {
  final bool isTab;
  final CardModel? initialCard;
  const ManageCardsScreen({super.key, this.isTab = false, this.initialCard});

  @override
  ConsumerState<ManageCardsScreen> createState() => _ManageCardsScreenState();}

class _ManageCardsScreenState extends ConsumerState<ManageCardsScreen> {

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.initialCard?.isOrganization == true) {
        return;
      }
      final viewModel = ref.read(cardViewModelProvider.notifier);
      if (viewModel.cards.isNotEmpty) {
        if (widget.initialCard != null) {
          final idx = viewModel.cards.indexWhere(
            (c) =>
                c.workProfileId == widget.initialCard!.workProfileId &&
                c.cardId == widget.initialCard!.cardId,
          );
          if (idx >= 0 && viewModel.currentIndex != idx) {
            viewModel.setCurrentIndex(idx);
          }
        }
        return;
      }
      final authViewModel = ref.read(authViewModelProvider.notifier);
      final user = authViewModel.currentUser;
      if (user != null) {
        final name = '${user.firstName ?? ""} ${user.lastName ?? ""}'.trim();
        viewModel.init(
          userId: user.id ?? "",
          fallbackName: name,
          fallbackPhone: user.phone ?? "",
          fallbackEmail: user.email,
        );
      }
    });
  }

  Future<String?> _cropImage(String filePath, bool isProfile) async {
    try {
      final croppedFile = await ImageCropper().cropImage(
        sourcePath: filePath,
        aspectRatio: isProfile
            ? const CropAspectRatio(ratioX: 1.0, ratioY: 1.0)
            : null,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop Image',
            toolbarColor: AppColors.primaryRed,
            toolbarWidgetColor: Colors.white,
            initAspectRatio: isProfile
                ? CropAspectRatioPreset.square
                : CropAspectRatioPreset.original,
            lockAspectRatio: isProfile,
          ),
          IOSUiSettings(title: 'Crop Image', aspectRatioLockEnabled: isProfile),
        ],
      );
      return croppedFile?.path;} catch (_) {
      return filePath;}}

  String _resolveImgUrl(String? filename, String type, String userId) {
    return UploadUrlResolver.resolve(filename, type: type);}

  Future<void> _pickAndCropImage(String sectionId, ImageSource source) async {
    if (kIsWeb && source == ImageSource.camera) source = ImageSource.gallery;
    final picker = ImagePicker();
    try {
      final bool isCompanyLogo = sectionId == 'section-company-logo';
      final picked = await picker.pickImage(
        source: source,
        imageQuality: isCompanyLogo ? 90 : 75,
        maxWidth: isCompanyLogo ? null : 1024,
        maxHeight: isCompanyLogo ? null : 1024,
      );
      if (picked == null || !mounted) return;

      final viewModel = ref.read(cardViewModelProvider.notifier);
      CroppedFile? croppedFile;

      if (sectionId == 'section-profile-image') {
        croppedFile = await ImageCropperHelper.cropProfileImage(
          picked.path,
          context: context,
        );} else if (sectionId == 'section-company-logo') {
        croppedFile = await ImageCropperHelper.cropCompanyLogo(
          picked.path,
          context: context,
        );}

      if (croppedFile != null && mounted) {
        final bool? confirmed = await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (ctx) => ImageConfirmSheet(
            imagePath: picked.path,
            croppedPath: croppedFile!.path,
            title: sectionId == 'section-profile-image'
                ? 'Confirm Profile Photo'
                : 'Confirm Company Logo',
            onConfirm: (finalPath) async {
              try {
                if (sectionId == 'section-profile-image') {
                  return await viewModel.handleUploadProfileImage(finalPath, null);
                } else {
                  return await viewModel.handleUploadCompanyLogo(finalPath, null);
                }
              } catch (_) {
                return false;
              }
            },
          ),
        );

        if (confirmed == true && mounted) {
          showGeneralDialog(
            context: context,
            barrierDismissible: false,
            barrierColor: Colors.black54,
            transitionDuration: const Duration(milliseconds: 300),
            pageBuilder: (_, _, _) => HeartbeatSuccessOverlay(
              message: sectionId == 'section-profile-image'
                  ? 'Profile photo uploaded!'
                  : 'Company logo uploaded!',
            ),
          );}}} catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update image: $e'),
            backgroundColor: Colors.red,
          ),
        );}}}

  void _showImageSourceSheet(String sectionId) {
    final viewModel = ref.read(cardViewModelProvider.notifier);
    if (viewModel.currentCard?.isOrganization == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Organization branding assets are managed by your administrator and cannot be modified.'),
          backgroundColor: Color(0xFF0284C7),
        ),
      );
      return;}

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(
                sectionId == 'section-profile-image'
                    ? 'Change Profile Photo'
                    : 'Change Company Logo',
                style: AppFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primaryRed.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.camera_alt_outlined,
                    color: AppColors.primaryRed,
                  ),
                ),
                title: Text(
                  'Take Photo',
                  style: AppFonts.poppins(fontWeight: FontWeight.w500),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndCropImage(sectionId, ImageSource.camera);},
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primaryRed.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.photo_library_outlined,
                    color: AppColors.primaryRed,
                  ),
                ),
                title: Text(
                  'Choose from Gallery',
                  style: AppFonts.poppins(fontWeight: FontWeight.w500),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndCropImage(sectionId, ImageSource.gallery);},
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.delete_outline, color: Colors.red.shade600),
                ),
                title: Text(
                  sectionId == 'section-profile-image' ? 'Remove Photo' : 'Remove Logo',
                  style: AppFonts.poppins(
                    fontWeight: FontWeight.w500,
                    color: Colors.red.shade600,
                  ),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  final viewModel = ref.read(cardViewModelProvider.notifier);
                  final authVm = ref.read(authViewModelProvider.notifier);
                  final currentUserId = authVm.currentUser?.id.toString() ?? viewModel.userId;
                  if (sectionId == 'section-profile-image') {
                    await viewModel.handleRemoveProfileImage(currentUserId);
                    if (context.mounted && authVm.currentUser != null) {
                      authVm.updateUser(authVm.currentUser!.copyWith(profileImage: ''));}} else {
                    await viewModel.handleRemoveCompanyLogo(currentUserId);}},
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );}

  void _showEditSheet(BuildContext context, String sectionId) {
    final viewModel = ref.read(cardViewModelProvider.notifier);
    final currentCard = widget.initialCard ?? viewModel.currentCard;
    if (currentCard?.isOrganization == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Organization card details are managed by your administrator and cannot be edited.'),
          backgroundColor: Color(0xFF0284C7),
        ),
      );
      return;}

    if (sectionId == 'section-profile-image' ||
        sectionId == 'section-company-logo') {
      _showImageSourceSheet(sectionId);
      return;}

    viewModel.openSection(sectionId);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return SectionEditSheet(
          sectionId: sectionId,
          cropImageCallback: _cropImage,
          resolveImgUrlCallback: _resolveImgUrl,
        );},
    ).then((_) {
      viewModel.closeSection(keepChanges: false);});}

  Future<void> _openGoogleMapLocationPicker(
    BuildContext context,
    CardProfileDetails details,
  ) async {
    final viewModel = ref.read(cardViewModelProvider.notifier);
    final currentCard = widget.initialCard ?? viewModel.currentCard;
    if (currentCard?.isOrganization == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Organization card details are managed by your administrator and cannot be edited.',
          ),
          backgroundColor: Color(0xFF0284C7),
        ),
      );
      return;
    }

    final initialAddr = details.companyAddress.isNotEmpty
        ? details.companyAddress
        : details.address;
    final initialBiz = details.companyName.isNotEmpty
        ? details.companyName
        : '${details.firstName} ${details.lastName}'.trim();

    await Navigator.of(context).push<BusinessLocationData>(
      MaterialPageRoute(
        builder: (_) => GoogleMapLocationScreen(
          initialLocation: details.businessLocation,
          initialBusinessName: initialBiz,
          initialAddress: initialAddr,
          onSaveLocation: (loc) => viewModel.updateBusinessLocation(loc),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeViewModel = ref.watch(themeViewModelProvider);
    final colors = themeViewModel.colors;
    ref.watch(cardViewModelProvider);
    final avatarSync = ref.watch(avatarSyncProvider);
    final viewModel = ref.read(cardViewModelProvider.notifier);

    // Listen for error/success messages only when this screen is actually visible
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final isVisible =
          !widget.isTab || ref.read(dashboardViewModelProvider).currentIndex == 10;
      if (!isVisible) return;

      if (viewModel.errorMessage != null &&
          viewModel.errorMessage!.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(viewModel.errorMessage!),
            backgroundColor: Colors.redAccent,
          ),
        );
        viewModel.clearMessages();
      }
      if (viewModel.successMessage.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(viewModel.successMessage),
            backgroundColor: Colors.green,
          ),
        );
        viewModel.clearMessages();
      }
    });

    if (viewModel.isLoading) {
      return const Center(
        child: LottieLoader(size: 80),
      );}

    final cardState = ref.watch(cardViewModelProvider);
    int matchedCardIndex = -1;
    CardModel? currentCard = viewModel.currentCard;
    if (widget.initialCard != null && cardState.cards.isNotEmpty) {
      matchedCardIndex = cardState.cards.indexWhere(
        (c) =>
            c.workProfileId == widget.initialCard!.workProfileId &&
            c.cardId == widget.initialCard!.cardId,
      );
      if (matchedCardIndex >= 0) {
        currentCard = cardState.cards[matchedCardIndex];
      } else {
        currentCard = viewModel.currentCard ?? widget.initialCard;
      }
    } else {
      currentCard ??= widget.initialCard;
    }
    final bool isCardSuspended =
        currentCard?.isSuspended ?? viewModel.isSuspended;
    final isOrganization = (widget.initialCard?.isOrganization == true) || (currentCard?.isOrganization == true);

    final orgDetails = (isOrganization && currentCard != null)
        ? CardProfileDetails(
            firstName: currentCard.name,
            companyName: currentCard.companyName,
            designation: currentCard.designation ?? '',
            email: currentCard.email ?? '',
            phone: currentCard.phone,
            profileImageName: currentCard.profileUrl ?? currentCard.profileImageName ?? '',
            companyLogoName: currentCard.companyLogo ?? '',
            companyEmails: (currentCard.email != null && currentCard.email!.isNotEmpty)
                ? [currentCard.email!]
                : [],
            contactNumbers: currentCard.phone.isNotEmpty ? [currentCard.phone] : [],
            whatsappNumbers: currentCard.phone.isNotEmpty ? [currentCard.phone] : [],
          )
        : null;

    final details = orgDetails ?? viewModel.selectedCardDetails ??
        (currentCard != null
            ? CardProfileDetails(
                firstName: currentCard.name,
                companyName: currentCard.companyName,
                email: currentCard.email ?? '',
                phone: currentCard.phone,
                profileImageName: currentCard.profileImageName ?? '',
                companyLogoName: currentCard.companyLogo ?? '',
                designation: currentCard.designation ?? '',
              )
            : null);
    final logoUrl = details != null
        ? _resolveImgUrl(details.companyLogoName, 'logo', viewModel.userId)
        : '';

    return Scaffold(
      extendBody: true,
      backgroundColor: Colors.transparent,
      appBar: null,
      bottomNavigationBar: const GlobalBottomNav(),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/login.png'),
            fit: BoxFit.cover,
          ),
        ),
        child: SafeArea(
          top: false,
          bottom: false,
          child: Column(
            children: [
              // Main Editor Panel
              Expanded(
              child: details == null
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: AppColors.primaryRed,
                            size: 48,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Failed to load card details',
                            style: AppFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: colors.text,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 32.0,
                            ),
                            child: Text(
                              'Please check your connection and ensure the backend server is running.',
                              textAlign: TextAlign.center,
                              style: AppFonts.poppins(
                                fontSize: 13,
                                color: colors.muted,
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryRed,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 12,
                              ),
                            ),
                            onPressed: () {
                              final authViewModel = ref.read(authViewModelProvider.notifier);
                              final user = authViewModel.currentUser;
                              if (user != null) {
                                final name =
                                    '${user.firstName ?? ""} ${user.lastName ?? ""}'
                                        .trim();
                                viewModel.init(
                                  userId: user.id ?? "",
                                  fallbackName: name,
                                  fallbackPhone: user.phone ?? "",
                                  fallbackEmail: user.email,
                                );} else if (viewModel.userId.isNotEmpty) {
                                viewModel.fetchCards(viewModel.userId);}},
                            icon: const Icon(Icons.refresh, size: 18),
                            label: Text(
                              'Retry',
                              style: AppFonts.poppins(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : SingleChildScrollView(
                      padding: EdgeInsets.zero,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (currentCard?.isOrganization == true)
                            Container(
                              margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F1E36),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFF0284C7).withValues(alpha: 0.5),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.lock_rounded, color: Color(0xFF38BDF8), size: 18),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Organization Card (Read-Only)\nAll details and branding are governed by your Organization Administrator.',
                                      style: AppFonts.poppins(
                                        fontSize: 11.5,
                                        color: Colors.white,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                          // Card Profile Preview Header (always interactive for Back navigation)
                          buildProfileHeader(
                            context,
                            viewModel,
                            details,
                            colors,
                            _resolveImgUrl,
                            _showEditSheet,
                            isOrganization: isOrganization,
                            showTopBar: !widget.isTab,
                            isSuspended: isCardSuspended,
                          ),

                          Transform.translate(
                            offset: const Offset(0, -24),
                            child: Container(
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: isCardSuspended
                                    ? const Color(0xFF1A1E29)
                                    : Colors.white,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(32),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 16,
                                    offset: const Offset(0, -4),
                                  ),
                                ],
                              ),
                              padding: EdgeInsets.fromLTRB(
                                16.0,
                                24.0,
                                16.0,
                                MediaQuery.paddingOf(context).bottom + 64.0,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (isCardSuspended && currentCard != null) ...[
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 18),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF11141C),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: Colors.redAccent.withValues(alpha: 0.5),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.pause_circle_filled_rounded,
                                            color: Colors.redAccent,
                                            size: 22,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              'This card is suspended.',
                                              style: AppFonts.poppins(
                                                color: Colors.white,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                          ElevatedButton(
                                            onPressed: () =>
                                                CardActionsHelper.confirmAndToggleSuspension(
                                              context,
                                              ref,
                                              card: currentCard!,
                                              cardIndex: matchedCardIndex >= 0
                                                  ? matchedCardIndex
                                                  : null,
                                            ),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: const Color(0xFF16A34A),
                                              foregroundColor: Colors.white,
                                              elevation: 0,
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 14,
                                                vertical: 8,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                            ),
                                            child: Text(
                                              'Unsuspend',
                                              style: AppFonts.poppins(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  IgnorePointer(
                                    ignoring: isCardSuspended,
                                    child: Opacity(
                                      opacity: isCardSuspended ? 0.35 : 1.0,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                  // Company Avatar & Details
                                  Column(
                                    children: [
                                      Stack(
                                        clipBehavior: Clip.none,
                                        alignment: Alignment.bottomRight,
                                        children: [
                                          Builder(
                                            builder: (context) {
                                              final fallbackLetter = details.companyName.isNotEmpty
                                                  ? details.companyName.substring(0, 1).toUpperCase()
                                                  : (details.firstName.isNotEmpty
                                                      ? details.firstName.substring(0, 1).toUpperCase()
                                                      : 'K');
                                              final Widget placeholder = Container(
                                                width: 82,
                                                height: 82,
                                                decoration: BoxDecoration(
                                                  color: Colors.transparent,
                                                  borderRadius: BorderRadius.circular(14),
                                                  border: Border.all(
                                                    color: Colors.grey.shade300,
                                                  ),
                                                ),
                                                child: Center(
                                                  child: Text(
                                                    fallbackLetter,
                                                    style: AppFonts.poppins(
                                                      fontSize: 26,
                                                      fontWeight: FontWeight.w500,
                                                      color: const Color(0xFF1E293B),
                                                    ),
                                                  ),
                                                ),
                                              );

                                              final wpId = currentCard?.workProfileId ?? 0;
                                              final localLogoPath = avatarSync.localLogoPathsByCard[wpId];
                                              final logoVersion = avatarSync.logoVersionsByCard[wpId] ??
                                                  avatarSync.profileImageVersion;
                                              final hasLocalLogo = localLogoPath != null && localLogoPath.isNotEmpty;

                                              return Padding(
                                                padding: EdgeInsets.only(
                                                  right: isOrganization ? 0 : 10,
                                                  bottom: isOrganization ? 0 : 6,
                                                ),
                                                child: (logoUrl.isNotEmpty || hasLocalLogo)
                                                    ? ConstrainedBox(
                                                        constraints: BoxConstraints(
                                                          minWidth: 82,
                                                          maxWidth: (MediaQuery.of(context).size.width - (isOrganization ? 32 : 42))
                                                              .clamp(82.0, double.infinity),
                                                          minHeight: 82,
                                                          maxHeight: 82,
                                                        ),
                                                        child: SmartMediaImage(
                                                          imageUrl: details.companyLogoName,
                                                          localFilePath: localLogoPath,
                                                          mediaType: 'logo',
                                                          imageVersion: logoVersion,
                                                          height: 82,
                                                          fit: BoxFit.contain,
                                                          errorBuilder: (_) => placeholder,
                                                        ),
                                                      )
                                                    : placeholder,
                                              );
                                            },
                                          ),
                                          if (!isOrganization)
                                            Positioned(
                                              bottom: 0,
                                              right: 0,
                                              child: GestureDetector(
                                                onTap: () => _showEditSheet(
                                                  context,
                                                  'section-company-logo',
                                                ),
                                                child: Container(
                                                  width: 24,
                                                  height: 24,
                                                  decoration: BoxDecoration(
                                                    color: AppColors.primaryRed,
                                                    shape: BoxShape.circle,
                                                    border: Border.all(
                                                      color: Colors.white,
                                                      width: 2,
                                                    ),
                                                  ),
                                                  child: const Icon(
                                                    Icons.camera_alt,
                                                    color: Colors.white,
                                                    size: 13,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        details.companyName.isNotEmpty
                                            ? details.companyName
                                            : 'Add Company Details',
                                        style: AppFonts.poppins(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF1E293B),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 18),
                                  // Professional Details Card
                                  buildSummaryCard(
                                    title: 'Professional Details',
                                    hasContent:
                                        details.companyName.isNotEmpty ||
                                        details.designation.isNotEmpty,
                                    onEdit: () => _showEditSheet(
                                      context,
                                      'section-company',
                                    ),
                                    colors: colors,
                                    isEditable: !isOrganization,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (details.companyName.isNotEmpty)
                                          buildFieldRow(
                                            icon: Icons.business,
                                            label: 'Organisation',
                                            value: details.companyName,
                                            iconColor: const Color(0xFFD32F2F),
                                            iconBg: const Color(0xFFFCF0F0),
                                          ),
                                        if (details.designation.isNotEmpty)
                                          buildFieldRow(
                                            icon: Icons.work_outline,
                                            label: 'Designation',
                                            value: details.designation,
                                            iconColor: const Color(0xFFD32F2F),
                                            iconBg: const Color(0xFFFCF0F0),
                                          ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 12),

                                  // Professional Address Card
                                  () {
                                    final displayAddress = details.companyAddress.isNotEmpty
                                        ? details.companyAddress
                                        : details.address;
                                    final displayPincode = details.companyPincode.isNotEmpty
                                        ? details.companyPincode
                                        : details.pincode;
                                    final displayDistrict = details.companyDistrict.isNotEmpty
                                        ? details.companyDistrict
                                        : (details.district.isNotEmpty
                                            ? details.district
                                            : (details.companyCity.isNotEmpty
                                                ? details.companyCity
                                                : details.city));
                                    final displayState = details.companyState.isNotEmpty
                                        ? details.companyState
                                        : details.state;

                                    return buildSummaryCard(
                                      title: 'Professional Address',
                                      hasContent:
                                          displayAddress.isNotEmpty ||
                                          displayPincode.isNotEmpty ||
                                          displayDistrict.isNotEmpty ||
                                          displayState.isNotEmpty,
                                      onEdit: () => _showEditSheet(
                                        context,
                                        'section-address',
                                      ),
                                      colors: colors,
                                      isEditable: !isOrganization,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (displayAddress.isNotEmpty ||
                                              displayDistrict.isNotEmpty ||
                                              displayState.isNotEmpty)
                                            buildFieldRow(
                                              icon: Icons.location_on_outlined,
                                              label: 'Address',
                                              value: [
                                                if (displayAddress.isNotEmpty)
                                                  displayAddress,
                                                [
                                                  if (displayDistrict.isNotEmpty)
                                                    displayDistrict,
                                                  if (displayState.isNotEmpty)
                                                    displayState,
                                                ]
                                                    .where((s) => s.isNotEmpty)
                                                    .join(', '),
                                              ]
                                                  .where((s) => s.isNotEmpty)
                                                  .join('\n'),
                                              iconColor: const Color(0xFFD32F2F),
                                              iconBg: const Color(0xFFFCF0F0),
                                            ),
                                          if (displayPincode.isNotEmpty)
                                            buildFieldRow(
                                              icon: Icons.pin_drop_outlined,
                                              label: 'Pin Code',
                                              value: displayPincode,
                                              iconColor: const Color(0xFFD32F2F),
                                              iconBg: const Color(0xFFFCF0F0),
                                            ),
                                        ],
                                      ),
                                    );}(),

                                  const SizedBox(height: 12),

                                  // Map Location Card
                                  buildSummaryCard(
                                    title: 'Map Location',
                                    hasContent: true,
                                    customButtonText: 'Edit',
                                    onEdit: () => _openGoogleMapLocationPicker(
                                      context,
                                      details,
                                    ),
                                    onClear: (!isOrganization &&
                                            details.businessLocation != null)
                                        ? () => ref
                                            .read(cardViewModelProvider.notifier)
                                            .clearBusinessLocation()
                                        : null,
                                    colors: colors,
                                    isEditable: !isOrganization,
                                    child: InkWell(
                                      onTap: isOrganization
                                          ? null
                                          : () => _openGoogleMapLocationPicker(
                                                context,
                                                details,
                                              ),
                                      borderRadius: BorderRadius.circular(10),
                                      child: buildFieldRow(
                                        icon: Icons.near_me_outlined,
                                        label: 'Pinned Map Location',
                                        value: details.businessLocation?.summaryDisplay ??
                                            'Tap to pin location on Map',
                                        iconColor: const Color(0xFFD32F2F),
                                        iconBg: const Color(0xFFFCF0F0),
                                      ),
                                    ),
                                  ),

                                  if (!isOrganization &&
                                      currentCard != null &&
                                      ref
                                          .watch(cardSearchSettingsProvider)
                                          .isCardEnabled(currentCard)) ...[
                                    const SizedBox(height: 12),
                                    CardProfessionsSection(
                                      activeCard: currentCard,
                                      colors: colors,
                                      isOrganization: isOrganization,
                                    ),
                                  ],

                                  const SizedBox(height: 12),

                                  // Professional Contact Details Card
                                  buildSummaryCard(
                                    title: 'Contact Details',
                                    hasContent:
                                        details.companyEmails.isNotEmpty ||
                                        details.contactNumbers.isNotEmpty ||
                                        details.whatsappNumbers.isNotEmpty,
                                    onEdit: () => _showEditSheet(
                                      context,
                                      'section-company-contact',
                                    ),
                                    colors: colors,
                                    isEditable: !isOrganization,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        ...details.companyEmails
                                            .asMap()
                                            .entries
                                            .map(
                                              (e) => buildFieldRow(
                                                icon: Icons.mail_outline,
                                                label:
                                                    'Email${e.key > 0 ? " ${e.key + 1}" : ""}',
                                                value: e.value,
                                                iconColor: const Color(
                                                  0xFFD32F2F,
                                                ),
                                                iconBg: const Color(0xFFFCF0F0),
                                              ),
                                            ),
                                        ...details.contactNumbers
                                            .asMap()
                                            .entries
                                            .map(
                                              (e) => buildFieldRow(
                                                icon: Icons.phone_outlined,
                                                label:
                                                    'Phone${e.key > 0 ? " ${e.key + 1}" : ""}',
                                                value: e.value,
                                                iconColor: const Color(
                                                  0xFFD32F2F,
                                                ),
                                                iconBg: const Color(0xFFFCF0F0),
                                              ),
                                            ),
                                        ...details.whatsappNumbers
                                            .asMap()
                                            .entries
                                            .map(
                                              (e) => buildFieldRow(
                                                customIcon: const WhatsAppLogoIcon(
                                                  size: 24,
                                                ),
                                                label:
                                                    'WhatsApp${e.key > 0 ? " ${e.key + 1}" : ""}',
                                                value: e.value,
                                                iconBg: const Color(0xFFE8F5E9),
                                              ),
                                            ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 12),

                                  // Social Media Card
                                  buildSummaryCard(
                                    title: 'Social Media',
                                    hasContent:
                                        details.fbLink.isNotEmpty ||
                                        details.instaLink.isNotEmpty ||
                                        details.linkedin.isNotEmpty ||
                                        details.xLink.isNotEmpty ||
                                        details.website.isNotEmpty,
                                    onEdit: () => _showEditSheet(
                                      context,
                                      'section-social',
                                    ),
                                    colors: colors,
                                    isEditable: !isOrganization,
                                    child: GridView.count(
                                      padding: EdgeInsets.zero,
                                      shrinkWrap: true,
                                      physics: const NeverScrollableScrollPhysics(),
                                      crossAxisCount: 2,
                                      crossAxisSpacing: 10,
                                      mainAxisSpacing: 10,
                                      childAspectRatio: 2.3,
                                      children: [
                                        if (details.fbLink.isNotEmpty)
                                          _buildSocialBox(
                                            icon: const Icon(Icons.facebook, color: Color(0xFF1877F2), size: 18),
                                            name: 'Facebook',
                                            url: details.fbLink,
                                          ),
                                        if (details.instaLink.isNotEmpty)
                                          _buildSocialBox(
                                            icon: const FaIcon(FontAwesomeIcons.instagram, color: Color(0xFFE1306C), size: 17),
                                            name: 'Instagram',
                                            url: details.instaLink,
                                          ),
                                        if (details.linkedin.isNotEmpty)
                                          _buildSocialBox(
                                            icon: const FaIcon(FontAwesomeIcons.linkedin, color: Color(0xFF0A66C2), size: 16),
                                            name: 'LinkedIn',
                                            url: details.linkedin,
                                          ),
                                        if (details.xLink.isNotEmpty)
                                          _buildSocialBox(
                                            icon: const FaIcon(FontAwesomeIcons.xTwitter, color: Color(0xFF14171A), size: 16),
                                            name: 'X / Twitter',
                                            url: details.xLink,
                                          ),
                                        ...details.website
                                            .where((w) => (w['url'] ?? '').toString().trim().isNotEmpty)
                                            .map((w) {
                                          final rawUrl = (w['url'] ?? '').toString().trim();
                                          final name = (w['name'] ?? '').toString().trim();
                                          return _buildSocialBox(
                                            icon: const Icon(Icons.language_outlined, color: AppColors.primaryRed, size: 18),
                                            name: name.isNotEmpty ? name : 'Website',
                                            url: rawUrl,
                                          );}),
                                      ],
                                    ),
                                   ),



                                   const SizedBox(height: 12),

                                   // About Card
                                   buildSummaryCard(
                                     title: 'About',
                                     hasContent: details.aboutCompany.isNotEmpty,
                                     onEdit: () => _showEditSheet(
                                       context,
                                       'section-about',
                                     ),
                                     colors: colors,
                                     isEditable: !isOrganization,
                                     child: HtmlWidget(
                                       details.aboutCompany.isNotEmpty
                                           ? details.aboutCompany.replaceAll('\n', '<br>')
                                           : '<span style="color:#999">No about info added yet.</span>',
                                       textStyle: AppFonts.poppins(
                                         fontSize: 13,
                                         color: colors.text,
                                         height: 1.4,
                                       ),
                                     ),
                                   ),

                                   const SizedBox(height: 12),

                                   // My Videos Section
                                   MyVideosSectionWidget(
                                     viewModel: viewModel,
                                     details: details,
                                     colors: colors,
                                     isOrganization: isOrganization,
                                   ),

                                   const SizedBox(height: 12),

                                   // Gallery Card
                                   buildSummaryCard(
                                     title: 'Gallery',
                                     hasContent: details.existingPhotos.isNotEmpty,
                                     onEdit: () => _showEditSheet(
                                       context,
                                       'section-gallery',
                                     ),
                                     colors: colors,
                                     isEditable: !isOrganization,
                                     child: GridView.builder(
                                       padding: EdgeInsets.zero,
                                       shrinkWrap: true,
                                       physics: const NeverScrollableScrollPhysics(),
                                       gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                         crossAxisCount: 3,
                                         crossAxisSpacing: 8,
                                         mainAxisSpacing: 8,
                                         childAspectRatio: 1.0,
                                       ),
                                       itemCount: details.existingPhotos.length,
                                       itemBuilder: (context, idx) {
                                         final photo = details.existingPhotos[idx];
                                         return Container(
                                           decoration: BoxDecoration(
                                             color: Colors.grey.shade100,
                                             borderRadius: BorderRadius.circular(8),
                                             border: Border.all(
                                               color: Colors.grey.shade300,
                                               width: 0.5,
                                             ),
                                           ),
                                           child: ClipRRect(
                                             borderRadius: BorderRadius.circular(8),
                                             child: SmartMediaImage(
                                               imageUrl: photo,
                                               mediaType: 'gallery',
                                               imageVersion: avatarSync.profileImageVersion,
                                               fit: BoxFit.cover,
                                               errorBuilder: (_) => Container(
                                                 color: colors.section,
                                                 child: Icon(
                                                   Icons.image,
                                                   color: colors.muted,
                                                 ),
                                               ),
                                             ),
                                           ),
                                         );},
                                     ),
                                   ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (!isOrganization && currentCard != null) ...[
                                    const SizedBox(height: 40),
                                    Row(
                                      children: [
                                          Expanded(
                                          child: SizedBox(
                                            height: 48,
                                            child: OutlinedButton.icon(
                                              onPressed: viewModel.isSaving
                                                  ? null
                                                  : () =>
                                                      CardActionsHelper.confirmAndToggleSuspension(
                                                    context,
                                                    ref,
                                                    card: currentCard!,
                                                    cardIndex: matchedCardIndex >= 0
                                                        ? matchedCardIndex
                                                        : null,
                                                  ),
                                              style: OutlinedButton.styleFrom(
                                                backgroundColor: Colors.white,
                                                foregroundColor: isCardSuspended
                                                    ? const Color(0xFF16A34A)
                                                    : AppColors.primaryRed,
                                                side: BorderSide(
                                                  color: isCardSuspended
                                                      ? const Color(0xFF16A34A)
                                                      : AppColors.primaryRed,
                                                  width: 1.2,
                                                ),
                                                elevation: 0,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                              ),
                                              icon: Icon(
                                                isCardSuspended
                                                    ? Icons.play_circle_outline_rounded
                                                    : Icons.pause_circle_outline_rounded,
                                                color: isCardSuspended
                                                    ? const Color(0xFF16A34A)
                                                    : AppColors.primaryRed,
                                                size: 18,
                                              ),
                                              label: Text(
                                                isCardSuspended ? 'Unsuspend' : 'Suspend',
                                                style: AppFonts.poppins(
                                                  color: isCardSuspended
                                                      ? const Color(0xFF16A34A)
                                                      : AppColors.primaryRed,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: SizedBox(
                                            height: 48,
                                            child: ElevatedButton.icon(
                                              onPressed: viewModel.isSaving
                                                  ? null
                                                  : () => CardActionsHelper.confirmAndDeleteCard(
                                                    context,
                                                    ref,
                                                    card: currentCard!,
                                                    cardIndex: matchedCardIndex >= 0
                                                        ? matchedCardIndex
                                                        : null,
                                                    popOnSuccess: !widget.isTab,
                                                  ),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: AppColors.primaryRed,
                                                foregroundColor: Colors.white,
                                                elevation: 0,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                              ),
                                              icon: const Icon(
                                                Icons.delete_outline_rounded,
                                                color: Colors.white,
                                                size: 18,
                                              ),
                                              label: Text(
                                                'Delete',
                                                style: AppFonts.poppins(
                                                  color: Colors.white,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (!currentCard.isPrimary) ...[
                                      const SizedBox(height: 14),
                                      Center(
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(8),
                                          onTap: () async {
                                            final targetIdx = matchedCardIndex >= 0
                                                ? matchedCardIndex
                                                : viewModel.currentIndex;
                                            final ok = await viewModel.setPrimaryCard(targetIdx);
                                            if (!context.mounted) return;
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  ok
                                                      ? 'Smart Card set as Primary!'
                                                      : (viewModel.errorMessage ?? 'Failed to set primary card'),
                                                  style: AppFonts.poppins(color: Colors.white),
                                                ),
                                                backgroundColor: ok
                                                    ? const Color(0xFF16A34A)
                                                    : AppColors.primaryRed,
                                              ),
                                            );
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 6,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.star_outline_rounded,
                                                  color: AppColors.primaryRed,
                                                  size: 18,
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  'Make Smart Card Primary',
                                                  style: AppFonts.poppins(
                                                    color: AppColors.primaryRed,
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w600,
                                                    decoration: TextDecoration.underline,
                                                    decorationColor: AppColors.primaryRed,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
              ),
            ],
          ),
        ),
      ),
    );}
  Widget _buildSocialBox({
    required Widget icon,
    required String name,
    required String url,
  }) {
    return InkWell(
      onTap: () {
        final raw = url.trim();
        if (raw.isEmpty) return;
        final target = raw.startsWith('http://') || raw.startsWith('https://')
            ? raw
            : 'https://$raw';
        launchUrl(Uri.parse(target), mode: LaunchMode.externalApplication);
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF0F0),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFFFFCDD2),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            icon,
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name,
                style: AppFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF334155),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
