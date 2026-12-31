import 'package:flutter/material.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/features/contacts_screen/presentation/view/widgets/category_picker_modal.dart';
import 'package:smartcard_flutter/features/contacts_screen/presentation/viewmodel/nearby_directory_viewmodel.dart';

/// Responsive sticky location + radius + search header placed at the top of the Dashboard.
class StickyLocationHeader extends StatelessWidget {
  final String locationLabel;
  final bool isUsingCurrentGps;
  final bool isResolvingLocation;
  final double radiusKm;
  final List<double> radiusOptionsKm;
  final String? selectedCategory;
  final List<String> categoryOptions;
  final ValueChanged<String?>? onCategoryChanged;
  final VoidCallback? onOpenMapPicker;
  final VoidCallback? onUseGpsLocation;
  final bool showChangeLocationButton;
  final ValueChanged<double> onRadiusChanged;
  final Widget searchField;
  final Widget? addButton;
  final bool isDark;

  const StickyLocationHeader({
    super.key,
    required this.locationLabel,
    required this.isUsingCurrentGps,
    required this.isResolvingLocation,
    required this.radiusKm,
    this.radiusOptionsKm = kNearbyRadiusOptionsKm,
    this.selectedCategory,
    this.categoryOptions = kDefaultDirectoryCategories,
    this.onCategoryChanged,
    this.onOpenMapPicker,
    this.onUseGpsLocation,
    this.showChangeLocationButton = true,
    required this.onRadiusChanged,
    required this.searchField,
    this.addButton,
    this.isDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final bool hasCategoryPicker = onCategoryChanged != null;
    final bool isWide = addButton == null
        ? (hasCategoryPicker ? screenWidth >= 900 : screenWidth >= 720)
        : screenWidth >= 900;
    final bool isCompact = screenWidth < 360;
    final double hPad = isCompact ? 12.0 : 16.0;

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF141820).withValues(alpha: 0.94)
            : Colors.white.withValues(alpha: 0.92),
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
            width: 1,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 8),
      child: isWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 4,
                  child: _buildLocationPill(context, isCompact: false),
                ),
                const SizedBox(width: 8),
                _buildRadiusDropdown(context, isCompact: false),
                if (hasCategoryPicker) ...[
                  const SizedBox(width: 8),
                  _buildCategoryDropdown(
                    context,
                    isCompact: false,
                    width: 152,
                  ),
                ],
                const SizedBox(width: 8),
                Expanded(
                  flex: 5,
                  child: searchField,
                ),
                if (addButton != null) ...[
                  const SizedBox(width: 8),
                  addButton!,
                ],
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildLocationPill(context, isCompact: isCompact),
                    ),
                    const SizedBox(width: 6),
                    _buildRadiusDropdown(context, isCompact: isCompact),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (hasCategoryPicker) ...[
                      _buildCategoryDropdown(
                        context,
                        isCompact: isCompact,
                        width: isCompact ? 116 : 132,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(child: searchField),
                    if (addButton != null) ...[
                      const SizedBox(width: 8),
                      addButton!,
                    ],
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildLocationPill(BuildContext context, {required bool isCompact}) {
    final bgColor = isDark
        ? Colors.grey.withValues(alpha: 0.18)
        : Colors.white.withValues(alpha: 0.90);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : AppColors.primaryRed.withValues(alpha: 0.25);

    return Container(
      height: isCompact ? 38 : 40,
      padding: const EdgeInsets.only(left: 8, right: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bool canChangeLocation =
              showChangeLocationButton && onOpenMapPicker != null;
          final bool compactButton = isCompact || constraints.maxWidth < 260;
          final locationText = Text(
            locationLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.poppins(
              fontSize: isCompact ? 11.5 : 12.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : const Color(0xFF1E293B),
            ),
          );
          return Row(
            children: [
              InkWell(
                onTap: onUseGpsLocation,
                borderRadius: BorderRadius.circular(10),
                child: Tooltip(
                  message: 'Use current GPS location',
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: AppColors.primaryRed.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: isResolvingLocation
                        ? const Padding(
                            padding: EdgeInsets.all(6),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primaryRed,
                            ),
                          )
                        : Icon(
                            isUsingCurrentGps
                                ? Icons.my_location_rounded
                                : Icons.location_on_rounded,
                            size: 15,
                            color: AppColors.primaryRed,
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: canChangeLocation
                    ? GestureDetector(
                        onTap: onOpenMapPicker,
                        behavior: HitTestBehavior.opaque,
                        child: locationText,
                      )
                    : locationText,
              ),
              if (canChangeLocation) ...[
                const SizedBox(width: 4),
                Material(
                  color: AppColors.primaryRed.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(9),
                  child: InkWell(
                    key: const ValueKey<String>('change_location_button'),
                    onTap: onOpenMapPicker,
                    borderRadius: BorderRadius.circular(9),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: compactButton ? 7 : 9,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.map_outlined,
                            size: 13,
                            color: AppColors.primaryRed,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            compactButton ? 'Change' : 'Change Location',
                            style: AppFonts.poppins(
                              fontSize: compactButton ? 10.5 : 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryRed,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildRadiusDropdown(BuildContext context, {required bool isCompact}) {
    final bgColor = isDark
        ? Colors.grey.withValues(alpha: 0.18)
        : Colors.white.withValues(alpha: 0.90);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : Colors.grey.withValues(alpha: 0.28);

    if (radiusOptionsKm.length <= 1) {
      final fixedKm = radiusOptionsKm.isNotEmpty ? radiusOptionsKm.first : radiusKm;
      return Container(
        key: const ValueKey<String>('radius_filter_badge'),
        height: isCompact ? 38 : 40,
        padding: EdgeInsets.symmetric(horizontal: isCompact ? 9 : 11),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.radar_rounded,
              size: 15,
              color: AppColors.primaryRed,
            ),
            const SizedBox(width: 4),
            Text(
              '${fixedKm.round()} km',
              style: AppFonts.poppins(
                fontSize: isCompact ? 11.5 : 12.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF1E293B),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      height: isCompact ? 38 : 40,
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 8 : 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<double>(
          key: const ValueKey<String>('radius_filter_dropdown'),
          value: radiusOptionsKm.contains(radiusKm) ? radiusKm : radiusOptionsKm.first,
          isDense: true,
          borderRadius: BorderRadius.circular(14),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: AppColors.primaryRed,
          ),
          style: AppFonts.poppins(
            fontSize: isCompact ? 11.5 : 12.5,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : const Color(0xFF1E293B),
          ),
          items: radiusOptionsKm.map((km) {
            return DropdownMenuItem<double>(
              value: km,
              child: Text('${km.round()} km'),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) onRadiusChanged(val);
          },
        ),
      ),
    );
  }

  Widget _buildCategoryDropdown(
    BuildContext context, {
    required bool isCompact,
    required double width,
  }) {
    final bool hasSelection = selectedCategory != null &&
        selectedCategory!.trim().isNotEmpty &&
        categoryOptions.contains(selectedCategory);
    final bgColor = hasSelection
        ? AppColors.primaryRed.withValues(alpha: 0.08)
        : (isDark
            ? Colors.grey.withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.90));
    final borderColor = hasSelection
        ? AppColors.primaryRed.withValues(alpha: 0.55)
        : (isDark
            ? Colors.white.withValues(alpha: 0.16)
            : Colors.grey.withValues(alpha: 0.28));

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: const ValueKey<String>('category_filter_button'),
        onTap: () => _openCategoryPickerSheet(context),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: width,
          height: isCompact ? 38 : 40,
          padding: EdgeInsets.symmetric(horizontal: isCompact ? 8 : 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: borderColor,
              width: hasSelection ? 1.3 : 1,
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.category_outlined,
                size: 14,
                color: AppColors.primaryRed,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  hasSelection ? selectedCategory! : 'Category',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.poppins(
                    fontSize: isCompact ? 11.5 : 12.5,
                    fontWeight: hasSelection ? FontWeight.w700 : FontWeight.w600,
                    color: hasSelection
                        ? AppColors.primaryRed
                        : (isDark ? Colors.white : const Color(0xFF1E293B)),
                  ),
                ),
              ),
              if (hasSelection)
                GestureDetector(
                  onTap: () => onCategoryChanged?.call(null),
                  behavior: HitTestBehavior.opaque,
                  child: const Padding(
                    padding: EdgeInsets.only(left: 2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: AppColors.primaryRed,
                    ),
                  ),
                )
              else
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: Color(0xFF475569),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openCategoryPickerSheet(BuildContext context) async {
    final selected = await showDirectoryCategoryPickerModal(
      context: context,
      categories: categoryOptions,
      selectedCategory: selectedCategory,
      title: 'Select Category',
      clearLabel: 'All Categories',
      isDark: isDark,
    );

    if (selected != null) {
      onCategoryChanged?.call(selected.cleared ? null : selected.value);
    }
  }
}
