import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/services/directory_category_service.dart';
import 'package:smartcard_flutter/features/contacts_screen/presentation/view/widgets/category_autocomplete_search_bar.dart';
import 'package:smartcard_flutter/features/contacts_screen/presentation/view/widgets/category_picker_modal.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/widgets/manage_cards_summary.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';

/// Opens the searchable business category picker directly for [cardKey]
/// and saves the chosen category to [cardSearchSettingsProvider].
Future<void> openCardCategorySearchPicker({
  required BuildContext context,
  required WidgetRef ref,
  required int cardKey,
  String? selectedCategory,
}) async {
  if (cardKey <= 0) return;

  final cards = ref.read(cardViewModelProvider).cards;
  final nearbyCategories =
      ref.read(nearbyDirectoryViewModelProvider).availableCategories;
  final categoryOptions = CardSearchSettingsState.buildBusinessCategories(
    nearbyCategories,
    cards,
  );
  final searchVm = ref.read(cardSearchSettingsProvider.notifier);

  DirectoryCategoryItem? pickedItem;
  final picked = await showDirectoryCategoryPickerModal(
    context: context,
    categories: categoryOptions,
    selectedCategory: selectedCategory,
    title: 'Select Business Category',
    clearLabel: 'Clear Category',
    isDark: Theme.of(context).brightness == Brightness.dark,
    onCategoryItemSelected: (item) {
      pickedItem = item;
    },
  );
  if (picked != null) {
    await searchVm.setCardCategory(
      cardKey,
      picked.cleared ? null : picked.value,
      categoryId: picked.cleared ? null : pickedItem?.id,
      parentCategoryName: picked.cleared ? null : pickedItem?.parentName,
      enableWhenSelected: !picked.cleared,
    );
  }
}

/// Scrolls to [sectionKey] (when mounted) and opens the category search picker
/// directly for [card].
Future<void> scrollToAndOpenCardCategorySearch({
  required BuildContext context,
  required WidgetRef ref,
  required GlobalKey sectionKey,
  required CardModel? card,
}) async {
  if (sectionKey.currentContext != null) {
    await Scrollable.ensureVisible(
      sectionKey.currentContext!,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: 0.15,
    );
  }
  if (!context.mounted || card == null) return;
  final key = CardSearchSettingsState.keyForCard(card);
  await openCardCategorySearchPicker(
    context: context,
    ref: ref,
    cardKey: key,
    selectedCategory:
        ref.read(cardSearchSettingsProvider).preferenceForKey(key).category,
  );
}

/// Categories selection & search card rendered directly in Manage Card Details
/// strictly for cards whose Search Enable toggle is active.
class CardDetailsCategoriesSection extends ConsumerWidget {
  final CardModel? activeCard;
  final AppColors colors;

  const CardDetailsCategoriesSection({
    super.key,
    this.activeCard,
    required this.colors,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cardState = ref.watch(cardViewModelProvider);
    final card = activeCard ?? cardState.currentCard;
    if (card == null || card.isOrganization) {
      return const SizedBox.shrink();
    }

    final int cardKey = CardSearchSettingsState.keyForCard(card);
    final searchSettings = ref.watch(cardSearchSettingsProvider);
    final pref = searchSettings.preferenceForKey(cardKey);
    if (!pref.isSearchEnabled) {
      return const SizedBox.shrink();
    }

    final searchVm = ref.read(cardSearchSettingsProvider.notifier);
    final nearbyCategories =
        ref.watch(nearbyDirectoryViewModelProvider).availableCategories;
    final categoryOptions = CardSearchSettingsState.buildBusinessCategories(
      nearbyCategories,
      cardState.cards,
    );
    final String? selectedCat = pref.category;
    final bool hasCategory = selectedCat != null && selectedCat.trim().isNotEmpty;
    final String parentName = (pref.parentCategoryName ?? '').trim();

    return KeyedSubtree(
      key: ValueKey<String>('card_details_categories_section_$cardKey'),
      child: buildSummaryCard(
        title: 'Categories',
        hasContent: true,
        customButtonText: hasCategory ? 'Change' : 'Search',
        customButtonIcon: Icons.search_rounded,
        onEdit: () => openCardCategorySearchPicker(
          context: context,
          ref: ref,
          cardKey: cardKey,
          selectedCategory: selectedCat,
        ),
        onClear: hasCategory
            ? () => searchVm.setCardCategory(
                  cardKey,
                  null,
                  enableWhenSelected: false,
                )
            : null,
        colors: colors,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasCategory) ...[
              InkWell(
                key: ValueKey<String>('card_details_selected_category_$cardKey'),
                onTap: () => openCardCategorySearchPicker(
                  context: context,
                  ref: ref,
                  cardKey: cardKey,
                  selectedCategory: selectedCat,
                ),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.category_rounded,
                        size: 18,
                        color: Color(0xFF047857),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              selectedCat,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.poppins(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF065F46),
                              ),
                            ),
                            if (parentName.isNotEmpty)
                              Text(
                                parentName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.poppins(
                                  fontSize: 11,
                                  color: const Color(0xFF047857),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: Color(0xFF047857),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            CategoryAutocompleteSearchBar(
              key: ValueKey<String>('card_details_category_search_$cardKey'),
              initialValue: selectedCat,
              hintText: 'Search category (Main or Subcategory)...',
              fallbackCategories: categoryOptions,
              onSelected: (item) {
                searchVm.setCardCategory(
                  cardKey,
                  item.name,
                  categoryId: item.id,
                  parentCategoryName: item.parentName,
                );
              },
              onCleared: () {
                searchVm.setCardCategory(
                  cardKey,
                  null,
                  enableWhenSelected: false,
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
