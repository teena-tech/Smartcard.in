import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/widgets/card_category_section.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';

/// Direct red underlined link displayed below Google Map Location only when the
/// card is enabled, opening the Details Categories search directly without App Settings.
class MapEnableSearchLink extends ConsumerWidget {
  final CardModel? activeCard;
  final VoidCallback? onTap;

  const MapEnableSearchLink({
    super.key,
    this.activeCard,
    this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchSettings = ref.watch(cardSearchSettingsProvider);
    final card = activeCard ?? ref.watch(cardViewModelProvider).currentCard;
    if (card == null || card.isOrganization) {
      return const SizedBox.shrink();
    }

    final int cardKey = CardSearchSettingsState.keyForCard(card);
    final pref = searchSettings.preferenceForKey(cardKey);
    if (!pref.isSearchEnabled) {
      return const SizedBox.shrink();
    }

    final String? cat = pref.category;
    final bool hasCategory = cat != null && cat.trim().isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(height: 14, color: Color(0xFFF1F5F9)),
        InkWell(
          key: const ValueKey<String>('map_enable_search_link'),
          borderRadius: BorderRadius.circular(10),
          onTap: onTap ??
              () => openCardCategorySearchPicker(
                    context: context,
                    ref: ref,
                    cardKey: cardKey,
                    selectedCategory: cat,
                  ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              children: [
                const Icon(
                  Icons.manage_search_rounded,
                  size: 18,
                  color: AppColors.primaryRed,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Search Categories',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryRed,
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.primaryRed,
                      decorationThickness: 1.5,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (hasCategory)
                  Flexible(
                    child: Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFF10B981).withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        cat,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.poppins(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF047857),
                        ),
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      'Select Category',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.poppins(
                        fontSize: 11,
                        color: const Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 13,
                  color: AppColors.primaryRed,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
