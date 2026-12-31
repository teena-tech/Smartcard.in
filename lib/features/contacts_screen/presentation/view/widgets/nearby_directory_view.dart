import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/services/contact_photo_resolver.dart';
import 'package:smartcard_flutter/core/services/contact_photo_service.dart';
import 'package:smartcard_flutter/core/services/directory_category_service.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/core/utils/avatar_helper.dart';
import 'package:smartcard_flutter/core/utils/contact_action_helper.dart';
import 'package:smartcard_flutter/core/utils/intent_launcher.dart';
import 'package:smartcard_flutter/core/utils/responsive.dart';
import 'package:smartcard_flutter/core/utils/title_case_formatter.dart';
import 'package:smartcard_flutter/core/widgets/app_profile_avatar.dart';
import 'package:smartcard_flutter/core/widgets/genie_hero_route.dart';
import 'package:smartcard_flutter/core/widgets/lottie_loader.dart';
import 'package:smartcard_flutter/core/widgets/whatsapp_logo_icon.dart';
import 'package:smartcard_flutter/features/contact_detail_screen/presentation/view/contact_detail_screen.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/app_contact.dart';
import 'package:smartcard_flutter/features/contacts_screen/presentation/viewmodel/nearby_directory_viewmodel.dart';
import 'package:smartcard_flutter/features/device_contact_detail_screen/presentation/view/device_contact_detail_screen.dart';

/// Priority-ranked location directory results view:
///   1. Highlighted SmartCard business users (nearest first)
///   2. Regular directory contacts (nearest first)
class NearbyDirectoryView extends StatelessWidget {
  final NearbyDirectoryState state;
  final ScrollController? scrollController;
  final Future<void> Function()? onRefresh;
  final VoidCallback? onOpenMapPicker;
  final VoidCallback onUseGpsLocation;
  final ValueChanged<double> onRadiusChanged;
  final VoidCallback? onClearSearch;
  final bool isDark;
  final bool embedded;

  const NearbyDirectoryView({
    super.key,
    required this.state,
    this.scrollController,
    this.onRefresh,
    this.onOpenMapPicker,
    required this.onUseGpsLocation,
    required this.onRadiusChanged,
    this.onClearSearch,
    this.isDark = false,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bool isDesktop = Responsive.isDesktop(context);
    final bool isWide = screenWidth >= 720;

    if (embedded) {
      return _buildBody(context, isDesktop: isDesktop, isWide: isWide);
    }

    return RefreshIndicator(
      color: AppColors.primaryRed,
      onRefresh: onRefresh ?? () async {},
      child: _buildBody(context, isDesktop: isDesktop, isWide: isWide),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required bool isDesktop,
    required bool isWide,
  }) {
    if (state.isLoading && !state.hasAnyMatches) {
      final loadingContent = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 16),
          const Center(child: LottieLoader(size: 72)),
          const SizedBox(height: 14),
          Text(
            state.isSearchingGooglePlaces
                ? 'Searching contacts & Google Maps within ${state.radiusKm.round()} km...'
                : 'Finding contacts within ${state.radiusKm.round()} km...',
            textAlign: TextAlign.center,
            style: AppFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : const Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Checking SmartCard contacts and businesses near ${state.locationLabel}',
            textAlign: TextAlign.center,
            style: AppFonts.poppins(
              fontSize: 12,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 16),
        ],
      );

      if (embedded) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: loadingContent,
        );
      }

      return ListView(
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        children: [loadingContent],
      );
    }

    final Widget resultsColumn = _buildResultsColumn(context, isWide: isWide);

    if (!embedded && isDesktop) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 7, child: resultsColumn),
            const SizedBox(width: 16),
            SizedBox(
              width: 310,
              child: NearbySearchAreaPanel(
                state: state,
                onOpenMapPicker: onOpenMapPicker,
                onUseGpsLocation: onUseGpsLocation,
                onRadiusChanged: onRadiusChanged,
                isDark: isDark,
              ),
            ),
          ],
        ),
      );
    }

    return resultsColumn;
  }

  Widget _buildResultsColumn(
    BuildContext context, {
    required bool isWide,
  }) {
    final bottomPad = embedded ? 12.0 : (MediaQuery.paddingOf(context).bottom + 28);
    if (!state.hasAnyMatches) {
      if (embedded) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: _buildEmptyStateCard(context),
        );
      }
      return ListView(
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 20, 16, bottomPad),
        children: [
          _buildEmptyStateCard(context),
        ],
      );
    }

    final smartCards = state.smartCardEntries;
    final regular = state.regularEntries;
    final googlePlaces = state.googleBusinessPlaces;
    final activeSearchLabel = state.searchQuery.trim().isNotEmpty
        ? state.searchQuery.trim()
        : (state.selectedCategory?.trim() ?? '');
    final resultChildren = <Widget>[
      if (state.isLoading) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: const LinearProgressIndicator(
            minHeight: 3,
            color: AppColors.primaryRed,
          ),
        ),
        const SizedBox(height: 8),
      ],

      // Quick Radius Bar + Match Summary
      _buildSummaryBanner(context),
      const SizedBox(height: 12),

      // Priority 1: SmartCard Highlighted Section
      if (smartCards.isNotEmpty) ...[
        _SectionBannerHeader(
          icon: Icons.verified_rounded,
          title: 'SmartCard Business Users',
          subtitle: 'First Priority • ${smartCards.length} nearby',
          badgeText: 'Priority 1',
          accentColor: AppColors.primaryRed,
          isDark: isDark,
        ),
        const SizedBox(height: 10),
        if (isWide)
          _buildResponsiveTwoColumnGrid(
            smartCards
                .map(
                  (entry) => _HighlightedSmartCardTile(
                    entry: entry,
                    isDark: isDark,
                    searchLogId: state.lastSearchLogId,
                    searchQuery: activeSearchLabel,
                    locationName: state.locationLabel,
                  ),
                )
                .toList(),
          )
        else
          ...smartCards.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _HighlightedSmartCardTile(
                entry: entry,
                isDark: isDark,
                searchLogId: state.lastSearchLogId,
                searchQuery: activeSearchLabel,
                locationName: state.locationLabel,
              ),
            ),
          ),
        const SizedBox(height: 14),
      ],

      // Priority 2: Normal Directory Contacts sorted by nearest distance
      if (regular.isNotEmpty) ...[
        _SectionBannerHeader(
          icon: Icons.people_alt_rounded,
          title: 'Contacts Nearby',
          subtitle: 'Nearest first • ${regular.length} found',
          badgeText: '${state.radiusKm.round()} km',
          accentColor: const Color(0xFF475569),
          isDark: isDark,
        ),
        const SizedBox(height: 8),
        ...regular.map(
          (entry) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _RegularNearbyContactTile(
              entry: entry,
              isDark: isDark,
              searchLogId: state.lastSearchLogId,
              searchQuery: activeSearchLabel,
              locationName: state.locationLabel,
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],

      // Priority 3: Google Maps Businesses (Outside Contacts) within 10 km
      if (googlePlaces.isNotEmpty) ...[
        _SectionBannerHeader(
          icon: Icons.store_mall_directory_rounded,
          title: 'Google Maps Businesses',
          subtitle: 'Category matches within ${state.radiusKm.round()} km • ${googlePlaces.length} found',
          badgeText: 'Google Maps',
          accentColor: const Color(0xFF0F766E),
          isDark: isDark,
        ),
        const SizedBox(height: 10),
        if (isWide)
          _buildResponsiveTwoColumnGrid(
            googlePlaces
                .map(
                  (place) => _GoogleBusinessPlaceCard(
                    place: place,
                    isDark: isDark,
                    searchLogId: state.lastSearchLogId,
                    searchQuery: activeSearchLabel,
                    locationName: state.locationLabel,
                  ),
                )
                .toList(),
          )
        else
          ...googlePlaces.map(
            (place) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _GoogleBusinessPlaceCard(
                place: place,
                isDark: isDark,
                searchLogId: state.lastSearchLogId,
                searchQuery: activeSearchLabel,
                locationName: state.locationLabel,
              ),
            ),
          ),
      ] else if (state.googlePlacesError != null &&
          state.isDirectoryActive) ...[
        _buildGooglePlacesNoticeBanner(),
      ],
    ];

    if (embedded) {
      return Padding(
        padding: EdgeInsets.fromLTRB(16, 6, 16, bottomPad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: resultChildren,
        ),
      );
    }

    return ListView(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(16, 6, 16, bottomPad),
      children: resultChildren,
    );
  }

  Widget _buildGooglePlacesNoticeBanner() {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? Colors.white10 : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFFDE68A),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: Color(0xFFD97706),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Google Maps search: ${state.googlePlacesError}',
              style: AppFonts.poppins(
                fontSize: 11.5,
                color: isDark ? Colors.white70 : const Color(0xFF92400E),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResponsiveTwoColumnGrid(List<Widget> items) {
    final List<Widget> rows = [];
    for (int i = 0; i < items.length; i += 2) {
      final left = items[i];
      final right = (i + 1 < items.length) ? items[i + 1] : null;
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: left),
              const SizedBox(width: 10),
              Expanded(child: right ?? const SizedBox.shrink()),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _buildSummaryBanner(BuildContext context) {
    final radiusLabel = '${state.radiusKm.round()} km';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.white.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.radar_rounded,
                size: 16,
                color: AppColors.primaryRed,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '${state.totalMatchesCount} within $radiusLabel of ${state.locationLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          if (kNearbyRadiusOptionsKm.length > 1)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: kNearbyRadiusOptionsKm.map((km) {
                final selected = (state.radiusKm - km).abs() < 0.01;
                return Padding(
                  padding: const EdgeInsets.only(left: 5),
                  child: ChoiceChip(
                    label: Text('${km.round()} km'),
                    selected: selected,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    selectedColor: AppColors.primaryRed,
                    backgroundColor: isDark
                        ? Colors.white10
                        : const Color(0xFFFEE2E2).withValues(alpha: 0.55),
                    labelStyle: AppFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : AppColors.primaryRed,
                    ),
                    onSelected: (_) => onRadiusChanged(km),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyStateCard(BuildContext context) {
    final radiusInt = state.radiusKm.round();
    final bool hasQuery = state.searchQuery.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.grey.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.primaryRed.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.location_off_rounded,
              size: 32,
              color: AppColors.primaryRed,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            kNearbyRadiusOptionsKm.length <= 1
                ? 'No contacts found within $radiusInt km.'
                : 'No contacts found within $radiusInt km. Try increasing the radius.',
            textAlign: TextAlign.center,
            style: AppFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Search center: ${state.locationLabel}',
            textAlign: TextAlign.center,
            style: AppFonts.poppins(
              fontSize: 12.5,
              color: Colors.grey[600],
            ),
          ),
          if (state.googlePlacesError != null &&
              state.googlePlacesError!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Google Maps search: ${state.googlePlacesError!}',
              textAlign: TextAlign.center,
              style: AppFonts.poppins(
                fontSize: 11.5,
                color: const Color(0xFFD97706),
              ),
            ),
          ] else if (state.locationNotice != null &&
              state.locationNotice!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              state.locationNotice!,
              textAlign: TextAlign.center,
              style: AppFonts.poppins(
                fontSize: 11.5,
                color: AppColors.primaryRed,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              if (kNearbyRadiusOptionsKm.length > 1 && radiusInt < 25)
                ElevatedButton.icon(
                  onPressed: () => onRadiusChanged(25.0),
                  icon: const Icon(Icons.zoom_out_map_rounded, size: 16),
                  label: const Text('Try 25 km'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryRed,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              if (kNearbyRadiusOptionsKm.length > 1 && radiusInt < 50)
                OutlinedButton.icon(
                  onPressed: () => onRadiusChanged(50.0),
                  icon: const Icon(Icons.radar_rounded, size: 16),
                  label: const Text('Try 50 km'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryRed,
                    side: const BorderSide(color: AppColors.primaryRed),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              if (onOpenMapPicker != null)
                OutlinedButton.icon(
                  onPressed: onOpenMapPicker,
                  icon: const Icon(Icons.map_outlined, size: 16),
                  label: const Text('Change Location'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isDark ? Colors.white : const Color(0xFF334155),
                    side: BorderSide(
                      color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              if (hasQuery && onClearSearch != null)
                TextButton(
                  onPressed: onClearSearch,
                  child: const Text('Clear Search'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Reusable desktop Search Area summary & controls side card.
class NearbySearchAreaPanel extends StatelessWidget {
  final NearbyDirectoryState state;
  final VoidCallback? onOpenMapPicker;
  final VoidCallback onUseGpsLocation;
  final ValueChanged<double> onRadiusChanged;
  final bool isDark;

  const NearbySearchAreaPanel({
    super.key,
    required this.state,
    this.onOpenMapPicker,
    required this.onUseGpsLocation,
    required this.onRadiusChanged,
    this.isDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isDark
        ? Colors.grey.withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.94);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.primaryRed.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.explore_rounded,
                  color: AppColors.primaryRed,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Search Area',
                  style: AppFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            state.locationLabel,
            style: AppFonts.poppins(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : const Color(0xFF1E293B),
            ),
          ),
          if (state.locationSubtitle != null &&
              state.locationSubtitle!.trim().isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              state.locationSubtitle!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.poppins(
                fontSize: 11.5,
                color: Colors.grey[600],
              ),
            ),
          ],
          if (onOpenMapPicker != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onOpenMapPicker,
                icon: const Icon(Icons.map_rounded, size: 17),
                label: const Text('Change Location on Map'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryRed,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onUseGpsLocation,
              icon: const Icon(Icons.my_location_rounded, size: 16),
              label: const Text('Detect My GPS'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryRed,
                side: const BorderSide(color: AppColors.primaryRed),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            kNearbyRadiusOptionsKm.length <= 1
                ? 'Search Radius: ${state.radiusKm.round()} km'
                : 'Radius Filter',
            style: AppFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.grey[600],
            ),
          ),
          if (kNearbyRadiusOptionsKm.length > 1) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: kNearbyRadiusOptionsKm.map((km) {
                final selected = (state.radiusKm - km).abs() < 0.01;
                return ChoiceChip(
                  label: Text('${km.round()} km${km == 10.0 ? ' (Default)' : ''}'),
                  selected: selected,
                  selectedColor: AppColors.primaryRed,
                  backgroundColor: const Color(0xFFFEE2E2).withValues(alpha: 0.6),
                  labelStyle: AppFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : AppColors.primaryRed,
                  ),
                  onSelected: (_) => onRadiusChanged(km),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 12),
          _StatRow(
            label: 'SmartCard Users (Priority 1)',
            value: '${state.smartCardEntries.length}',
            highlight: true,
          ),
          const SizedBox(height: 6),
          _StatRow(
            label: 'Regular Contacts',
            value: '${state.regularEntries.length}',
          ),
          const SizedBox(height: 6),
          _StatRow(
            label: 'Google Maps Businesses',
            value: '${state.googleBusinessPlaces.length}',
          ),
          const SizedBox(height: 6),
          _StatRow(
            label: 'Total Directory Pool',
            value: '${state.totalDirectoryContacts}',
          ),
        ],
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _StatRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: AppFonts.poppins(fontSize: 12, color: Colors.grey[600]),
          ),
        ),
        Text(
          value,
          style: AppFonts.poppins(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: highlight ? AppColors.primaryRed : const Color(0xFF1E293B),
          ),
        ),
      ],
    );
  }
}

class _SectionBannerHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String badgeText;
  final Color accentColor;
  final bool isDark;

  const _SectionBannerHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badgeText,
    required this.accentColor,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 17, color: accentColor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              Text(
                subtitle,
                style: AppFonts.poppins(
                  fontSize: 11,
                  color: Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: accentColor.withValues(alpha: 0.28)),
          ),
          child: Text(
            badgeText,
            style: AppFonts.poppins(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: accentColor,
            ),
          ),
        ),
      ],
    );
  }
}

class _HighlightedSmartCardTile extends ConsumerWidget {
  final NearbyDirectoryEntry entry;
  final bool isDark;
  final int? searchLogId;
  final String searchQuery;
  final String locationName;

  const _HighlightedSmartCardTile({
    required this.entry,
    required this.isDark,
    this.searchLogId,
    this.searchQuery = '',
    this.locationName = '',
  });

  void _logAction(String actionType) {
    final c = entry.contact;
    final rawCardId = c.id.startsWith('dir_card_')
        ? int.tryParse(c.id.substring(9))
        : (c.id.startsWith('own_searchable_')
            ? int.tryParse(c.id.substring(15))
            : int.tryParse(c.id));
    final effectivePhone = c.phone.trim().isNotEmpty
        ? c.phone.trim()
        : (entry.appContact?.primaryPhone.trim() ?? '');
    final effectiveWebsite = c.website.trim().isNotEmpty
        ? c.website.trim()
        : (actionType == 'view_card' ? (c.cardUrl?.trim() ?? '') : '');
    unawaited(
      DirectoryCategoryService.instance.logDirectoryAction(
        searchLogId: searchLogId,
        actionType: actionType,
        resultSource: 'smartcard',
        targetCardId: rawCardId,
        targetUserId: int.tryParse(c.matchedUserId ?? ''),
        targetName: c.name.trim().isNotEmpty ? c.name.trim() : c.company.trim(),
        targetCategory: entry.category,
        targetPhone: effectivePhone,
        targetWebsite: effectiveWebsite,
        targetAddress: c.address,
        distanceKm: entry.distanceKm,
        searchQuery: searchQuery,
        locationName: locationName,
      ),
    );
  }

  void _openViewCard(BuildContext context) {
    _logAction('view_card');
    Navigator.push(
      context,
      GeniePageRoute(
        page: ContactDetailScreen(contact: entry.contact),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = entry.contact;
    final displayName = TitleCaseFormatter.toTitleCase(
      c.name.trim().isNotEmpty ? c.name.trim() : 'SmartCard Business',
    );
    final gradient = AvatarHelper.getGradient(displayName);
    final phoneText = c.phone.trim().isNotEmpty
        ? ContactActionHelper.formatDisplayPhone(c.phone)
        : '';

    return Container(
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF2B1418),
                  Color(0xFF1F1215),
                ],
              )
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFFFFF), Color(0xFFFFF2F2)],
              ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.primaryRed.withValues(alpha: 0.45),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryRed.withValues(alpha: 0.09),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openViewCard(context),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Avatar + Name + SmartCard Badge + Distance Pill
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _NearbyContactAvatar(
                      entry: entry,
                      displayName: displayName,
                      gradient: gradient,
                      size: 46,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.poppins(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.verified_rounded,
                                size: 16,
                                color: AppColors.primaryRed,
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryRed.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'SmartCard',
                                  style: AppFonts.poppins(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryRed,
                                  ),
                                ),
                              ),
                              if (entry.category.isNotEmpty)
                                Text(
                                  entry.category,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.poppins(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.grey[700],
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryRed,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.near_me_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            entry.distanceBadgeText,
                            style: AppFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                if (entry.locationLabel.isNotEmpty || phoneText.isNotEmpty) ...[
                  const SizedBox(height: 9),
                  if (entry.locationLabel.isNotEmpty)
                    Row(
                      children: [
                        Icon(
                          entry.hasExplicitMapLocation
                              ? Icons.pin_drop_rounded
                              : Icons.location_on_outlined,
                          size: 14,
                          color: AppColors.primaryRed,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            entry.locationLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.poppins(
                              fontSize: 12,
                              color: isDark
                                  ? Colors.white70
                                  : const Color(0xFF475569),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],

                const SizedBox(height: 10),

                // Quick-Action Buttons: Call, WhatsApp, View Card
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionPill(
                        icon: Icons.call_rounded,
                        label: 'Call',
                        fgColor: AppColors.primaryRed,
                        bgColor: Colors.white,
                        borderColor:
                            AppColors.primaryRed.withValues(alpha: 0.28),
                        onTap: () {
                          _logAction('call');
                          ContactActionHelper.handleCall(
                            context,
                            contact: c.phone.isNotEmpty || entry.appContact == null ? c : entry.appContact,
                            contactName: displayName,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: _QuickActionPill(
                        customIcon: const WhatsAppLogoIcon(size: 15),
                        label: 'WhatsApp',
                        fgColor: const Color(0xFF15803D),
                        bgColor: const Color(0xFFF0FDF4),
                        borderColor:
                            const Color(0xFF16A34A).withValues(alpha: 0.3),
                        onTap: () {
                          _logAction('whatsapp');
                          ContactActionHelper.handleWhatsApp(
                            context,
                            contact: c.phone.isNotEmpty || entry.appContact == null ? c : entry.appContact,
                            contactName: displayName,
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: _QuickActionPill(
                        icon: Icons.badge_rounded,
                        label: 'View Card',
                        fgColor: Colors.white,
                        bgColor: AppColors.primaryRed,
                        borderColor: AppColors.primaryRed,
                        onTap: () => _openViewCard(context),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  final IconData? icon;
  final Widget? customIcon;
  final String label;
  final Color fgColor;
  final Color bgColor;
  final Color borderColor;
  final VoidCallback onTap;

  const _QuickActionPill({
    this.icon,
    this.customIcon,
    required this.label,
    required this.fgColor,
    required this.bgColor,
    required this.borderColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (customIcon != null)
                customIcon!
              else if (icon != null)
                Icon(icon, size: 14, color: fgColor),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: fgColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RegularNearbyContactTile extends StatelessWidget {
  final NearbyDirectoryEntry entry;
  final bool isDark;
  final int? searchLogId;
  final String searchQuery;
  final String locationName;

  const _RegularNearbyContactTile({
    required this.entry,
    required this.isDark,
    this.searchLogId,
    this.searchQuery = '',
    this.locationName = '',
  });

  void _logAction(String actionType) {
    final c = entry.contact;
    final effectivePhone = c.phone.trim().isNotEmpty
        ? c.phone.trim()
        : (entry.appContact?.primaryPhone.trim() ?? '');
    unawaited(
      DirectoryCategoryService.instance.logDirectoryAction(
        searchLogId: searchLogId,
        actionType: actionType,
        resultSource: 'contact',
        targetCardId: int.tryParse(c.id),
        targetUserId: int.tryParse(c.matchedUserId ?? ''),
        targetName: c.name.trim().isNotEmpty ? c.name.trim() : c.company.trim(),
        targetCategory: entry.category,
        targetPhone: effectivePhone,
        targetWebsite: c.website,
        targetAddress: c.address,
        distanceKm: entry.distanceKm,
        searchQuery: searchQuery,
        locationName: locationName,
      ),
    );
  }

  void _openDetail(BuildContext context) {
    _logAction('card_open');
    final AppContact? dev = entry.appContact;
    if (dev != null &&
        (entry.contact.source == 'phone' ||
            entry.contact.id.startsWith('phone_'))) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DeviceContactDetailScreen(contactId: dev.id),
        ),
      );
      return;
    }
    Navigator.push(
      context,
      GeniePageRoute(page: ContactDetailScreen(contact: entry.contact)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = entry.contact;
    final displayName = TitleCaseFormatter.toTitleCase(
      c.name.trim().isNotEmpty ? c.name.trim() : 'Contact',
    );
    final gradient = AvatarHelper.getGradient(displayName);
    final subtitle = [
      if (entry.category.isNotEmpty) entry.category,
      if (entry.locationLabel.isNotEmpty) entry.locationLabel,
    ].join(' • ');

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? Colors.grey.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE5E7EB),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openDetail(context),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                _NearbyContactAvatar(
                  entry: entry,
                  displayName: displayName,
                  gradient: gradient,
                  size: 42,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.poppins(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white10
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    entry.distanceBadgeText,
                    style: AppFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? Colors.white70
                          : const Color(0xFF334155),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                IconButton(
                  icon: const Icon(
                    Icons.call_rounded,
                    size: 18,
                    color: AppColors.primaryRed,
                  ),
                  tooltip: 'Call',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    _logAction('call');
                    ContactActionHelper.handleCall(
                      context,
                      contact: c.phone.isNotEmpty || entry.appContact == null ? c : entry.appContact,
                      contactName: displayName,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NearbyContactAvatar extends StatelessWidget {
  final NearbyDirectoryEntry entry;
  final String displayName;
  final List<Color> gradient;
  final double size;

  const _NearbyContactAvatar({
    required this.entry,
    required this.displayName,
    required this.gradient,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final c = entry.contact;
    final dev = entry.appContact;
    final devPhoto = dev?.photo;
    if (devPhoto != null && devPhoto.isNotEmpty) {
      return AppProfileAvatar(
        id: c.id,
        name: displayName,
        avatarBytes: devPhoto,
        size: size,
        enableHero: false,
        gradientColors: gradient,
        isSmartCardUser: entry.isSmartCardUser,
        isBusiness: entry.isSmartCardUser || c.company.trim().isNotEmpty,
      );
    }

    return FutureBuilder<Uint8List?>(
      initialData: ContactPhotoService.getCachedPhoto(
        contactId: dev?.id ?? c.id,
        phone: c.phone.isNotEmpty ? c.phone : dev?.primaryPhone,
      ),
      future: ContactPhotoService.getBestPhoto(
        contactId: dev?.id ?? c.id,
        phone: c.phone.isNotEmpty ? c.phone : dev?.primaryPhone,
      ),
      builder: (context, snapshot) {
        final photoBytes = snapshot.data;
        final resolvedUrl =
            (photoBytes == null || photoBytes.isEmpty)
                ? ContactPhotoResolver.resolveScannedPhotoSource(c)
                : null;
        return AppProfileAvatar(
          id: c.id,
          name: displayName,
          avatarUrl: resolvedUrl,
          avatarBytes:
              (photoBytes != null && photoBytes.isNotEmpty) ? photoBytes : null,
          size: size,
          enableHero: false,
          gradientColors: gradient,
          isSmartCardUser: entry.isSmartCardUser,
          isBusiness: entry.isSmartCardUser || c.company.trim().isNotEmpty,
        );
      },
    );
  }
}

class _GoogleBusinessPlaceCard extends StatelessWidget {
  final NearbyPlaceItem place;
  final bool isDark;
  final int? searchLogId;
  final String searchQuery;
  final String locationName;

  const _GoogleBusinessPlaceCard({
    required this.place,
    required this.isDark,
    this.searchLogId,
    this.searchQuery = '',
    this.locationName = '',
  });

  void _logAction(String actionType) {
    unawaited(
      DirectoryCategoryService.instance.logDirectoryAction(
        searchLogId: searchLogId,
        actionType: actionType,
        resultSource: 'google_maps',
        targetPlaceId: place.id,
        targetName: place.name,
        targetCategory: place.categoryLabel,
        targetPhone: place.phoneNumber,
        targetWebsite: place.websiteUrl,
        targetAddress: place.address,
        distanceKm: place.distanceMeters.isFinite && place.distanceMeters >= 0
            ? place.distanceMeters / 1000.0
            : null,
        searchQuery: searchQuery,
        locationName: locationName,
      ),
    );
  }

  String get _distanceBadge {
    final meters = place.distanceMeters;
    if (!meters.isFinite || meters < 0) return '0.0 km';
    if (meters < 100) return '${meters.round()} m';
    return '${(meters / 1000.0).toStringAsFixed(1)} km';
  }

  void _openDirections(BuildContext context) {
    _logAction('directions');
    IntentLauncher.openPlaceOnGoogleMaps(
      context,
      latitude: place.latitude,
      longitude: place.longitude,
      placeId: place.id,
      googleMapsUrl: place.googleMapsUrl,
      label: place.name,
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color mapsAccent = Color(0xFF0F766E);
    final category = place.categoryLabel;
    final phone = (place.phoneNumber ?? '').trim();
    final website = (place.websiteUrl ?? '').trim();
    final rating = place.formattedRating;

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF162221)
            : Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: mapsAccent.withValues(alpha: 0.30),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openDirections(context),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: mapsAccent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.storefront_rounded,
                        size: 22,
                        color: mapsAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            place.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.poppins(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: mapsAccent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  category.isNotEmpty ? category : 'Google Maps',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.poppins(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: mapsAccent,
                                  ),
                                ),
                              ),
                              if (rating != null)
                                Text(
                                  place.userRatingCount != null
                                      ? '$rating (${place.userRatingCount})'
                                      : rating,
                                  style: AppFonts.poppins(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFFD97706),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: mapsAccent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.near_me_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            _distanceBadge,
                            style: AppFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (place.address.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 14,
                        color: mapsAccent,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          place.address,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.poppins(
                            fontSize: 12,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (phone.isNotEmpty) ...[
                      Expanded(
                        child: _QuickActionPill(
                          icon: Icons.call_rounded,
                          label: 'Call',
                          fgColor: mapsAccent,
                          bgColor: Colors.white,
                          borderColor: mapsAccent.withValues(alpha: 0.30),
                          onTap: () {
                            _logAction('call');
                            IntentLauncher.makePhoneCall(context, phone);
                          },
                        ),
                      ),
                      const SizedBox(width: 7),
                    ],
                    if (website.isNotEmpty) ...[
                      Expanded(
                        child: _QuickActionPill(
                          icon: Icons.language_rounded,
                          label: 'Website',
                          fgColor: const Color(0xFF334155),
                          bgColor: const Color(0xFFF8FAFC),
                          borderColor: const Color(0xFFCBD5E1),
                          onTap: () {
                            _logAction('website');
                            IntentLauncher.openWebsite(context, website);
                          },
                        ),
                      ),
                      const SizedBox(width: 7),
                    ],
                    Expanded(
                      child: _QuickActionPill(
                        icon: Icons.directions_rounded,
                        label: 'Directions',
                        fgColor: Colors.white,
                        bgColor: mapsAccent,
                        borderColor: mapsAccent,
                        onTap: () => _openDirections(context),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
