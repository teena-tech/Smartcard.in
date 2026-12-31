import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/services/profession_service.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/select_professions_screen.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';

/// Multi-select PROFESSIONS card positioned directly below MAP LOCATION on
/// Manage Card Details. Lets users view, add, remove, quick-pick, or search 2-3 professions.
class CardProfessionsSection extends ConsumerStatefulWidget {
  final CardModel? activeCard;
  final AppColors colors;
  final bool isOrganization;

  const CardProfessionsSection({
    super.key,
    this.activeCard,
    required this.colors,
    this.isOrganization = false,
  });

  @override
  ConsumerState<CardProfessionsSection> createState() =>
      _CardProfessionsSectionState();
}

class _CardProfessionsSectionState
    extends ConsumerState<CardProfessionsSection> {
  static const Color _themeRed = Color(0xFFD31919);

  final TextEditingController _inlineSearchCtrl = TextEditingController();
  final FocusNode _inlineFocusNode = FocusNode();
  String _inlineQuery = '';

  @override
  void dispose() {
    _inlineSearchCtrl.dispose();
    _inlineFocusNode.dispose();
    super.dispose();
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: AppFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
          backgroundColor: isError ? _themeRed : const Color(0xFF1E293B),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _openFullSelector(
    int cardKey,
    List<ProfessionItem> selected, {
    bool autoFocusSearch = false,
  }) async {
    _inlineFocusNode.unfocus();
    await SelectProfessionsScreen.open(
      context,
      cardKey: cardKey,
      initialSelected: selected,
      autoFocusSearch: autoFocusSearch,
    );
  }

  Future<void> _handleInlineAdd(int cardKey, ProfessionItem item) async {
    final res = await ref
        .read(cardProfessionsProvider.notifier)
        .addInlineProfession(cardKey, item);
    if (!mounted) return;

    if (res.hitMaxLimit) {
      _showMessage(
        'You can select a maximum of $kMaxProfessionsSelection professions',
      );
      return;
    }
    if (res.error != null) {
      _showMessage(res.error!, isError: true);
      return;
    }
    if (res.added) {
      _inlineSearchCtrl.clear();
      setState(() => _inlineQuery = '');
      _inlineFocusNode.unfocus();
    }
  }

  Future<void> _handleInlineRemove(int cardKey, ProfessionItem item) async {
    final res = await ref
        .read(cardProfessionsProvider.notifier)
        .removeInlineProfession(cardKey, item);
    if (!mounted) return;

    if (res.removed && res.belowMinimum) {
      _showMessage(
        'Select at least $kMinProfessionsSelection professions to save to your profile',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cardState = ref.watch(cardViewModelProvider);
    final card = widget.activeCard ?? cardState.currentCard;
    final searchSettings = ref.watch(cardSearchSettingsProvider);
    if (card == null ||
        card.isOrganization ||
        widget.isOrganization ||
        !searchSettings.isCardEnabled(card)) {
      return const SizedBox.shrink();
    }

    final int cardKey = CardSearchSettingsState.keyForCard(card);
    final profState = ref.watch(cardProfessionsProvider);
    final selected = profState.professionsForKey(cardKey);
    final catalog = profState.catalog.isNotEmpty
        ? profState.catalog
        : kDefaultProfessionsCatalog;

    final q = _inlineQuery.trim().toLowerCase();
    final inlineMatches = q.isEmpty
        ? const <ProfessionItem>[]
        : catalog
            .where((p) =>
                p.name.toLowerCase().contains(q) ||
                p.category.toLowerCase().contains(q) ||
                (p.subtitle ?? '').toLowerCase().contains(q))
            .take(5)
            .toList();

    final count = selected.length;
    final String statusLabel;
    final Color statusColor;
    if (count >= kMaxProfessionsSelection) {
      statusLabel = '$count/$kMaxProfessionsSelection Selected (Maximum $kMaxProfessionsSelection)';
      statusColor = const Color(0xFF475569);
    } else if (count >= kMinProfessionsSelection) {
      statusLabel = '$count/$kMaxProfessionsSelection Selected';
      statusColor = const Color(0xFF15803D);
    } else {
      statusLabel = '$count/$kMaxProfessionsSelection Selected (Select 2-3)';
      statusColor = const Color(0xFFB45309);
    }

    return KeyedSubtree(
      key: ValueKey<String>('card_professions_section_$cardKey'),
      child: Container(
        padding: const EdgeInsets.all(16.0),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFFE5E7EB),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PROFESSIONS',
                        style: AppFonts.poppins(
                          color: const Color(0xFF1E293B),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Select 2-3 Professions',
                        style: AppFonts.poppins(
                          color: const Color(0xFF64748B),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _HeaderPillButton(
                  key: ValueKey<String>('card_professions_add_btn_$cardKey'),
                  icon: Icons.add_rounded,
                  label: 'Add',
                  onTap: () => _openFullSelector(cardKey, selected),
                ),
                const SizedBox(width: 6),
                _HeaderPillButton(
                  key: ValueKey<String>('card_professions_search_btn_$cardKey'),
                  icon: Icons.search_rounded,
                  label: 'Search',
                  onTap: () => _openFullSelector(
                    cardKey,
                    selected,
                    autoFocusSearch: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: ValueKey<String>('card_professions_inline_search_$cardKey'),
              controller: _inlineSearchCtrl,
              focusNode: _inlineFocusNode,
              onChanged: (v) => setState(() => _inlineQuery = v),
              style: AppFonts.poppins(
                fontSize: 13,
                color: const Color(0xFF0F172A),
              ),
              decoration: InputDecoration(
                hintText: 'Search professions (e.g. Developer, Doctor...',
                hintStyle: AppFonts.poppins(
                  fontSize: 12.5,
                  color: const Color(0xFF64748B),
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 19,
                  color: Color(0xFF334155),
                ),
                suffixIcon: _inlineQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _inlineSearchCtrl.clear();
                          setState(() => _inlineQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFFFCFCFD),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _themeRed, width: 1.3),
                ),
              ),
            ),
            if (inlineMatches.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFFAFAFA),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < inlineMatches.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, color: Color(0xFFE2E8F0)),
                      Builder(
                        builder: (_) {
                          final item = inlineMatches[i];
                          final alreadyPicked = selected.any(
                            (s) =>
                                s.id == item.id ||
                                s.name.toLowerCase() ==
                                    item.name.toLowerCase(),
                          );
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              item.iconData,
                              size: 18,
                              color: alreadyPicked
                                  ? _themeRed
                                  : const Color(0xFF475569),
                            ),
                            title: Text(
                              item.name,
                              style: AppFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                            subtitle: (item.subtitle ?? '').isNotEmpty
                                ? Text(
                                    item.subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.poppins(
                                      fontSize: 11,
                                      color: const Color(0xFF64748B),
                                    ),
                                  )
                                : null,
                            trailing: Icon(
                              alreadyPicked
                                  ? Icons.check_circle_rounded
                                  : Icons.add_circle_outline_rounded,
                              size: 20,
                              color: alreadyPicked
                                  ? _themeRed
                                  : const Color(0xFF64748B),
                            ),
                            onTap: alreadyPicked
                                ? null
                                : () => _handleInlineAdd(cardKey, item),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ] else if (q.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'No profession matches "${_inlineQuery.trim()}"',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.poppins(
                          fontSize: 12,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    TextButton(
                      onPressed: () => _openFullSelector(
                        cardKey,
                        selected,
                        autoFocusSearch: true,
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: _themeRed,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Browse All',
                        style: AppFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _themeRed,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (selected.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: selected
                    .map(
                      (item) => _InlineSelectedRedChip(
                        item: item,
                        onRemove: () => _handleInlineRemove(cardKey, item),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 10),
            ] else ...[
              InkWell(
                onTap: () => _openFullSelector(cardKey, selected),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF5F5),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _themeRed.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.work_outline_rounded,
                        size: 18,
                        color: _themeRed,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Tap to select 2 to 3 professions for this card',
                          style: AppFonts.poppins(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF475569),
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: _themeRed,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Text(
                  statusLabel,
                  style: AppFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: statusColor,
                  ),
                ),
                if (profState.isSaving) ...[
                  const SizedBox(width: 8),
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: _themeRed,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _HeaderPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFD31919);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: red.withValues(alpha: 0.42),
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: red, size: 14),
              const SizedBox(width: 4),
              Text(
                label,
                style: AppFonts.poppins(
                  color: red,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineSelectedRedChip extends StatelessWidget {
  final ProfessionItem item;
  final VoidCallback onRemove;

  const _InlineSelectedRedChip({
    required this.item,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 6, 7, 6),
      decoration: BoxDecoration(
        color: const Color(0xFFD31919),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            item.iconData,
            size: 14,
            color: Colors.white,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: onRemove,
            borderRadius: BorderRadius.circular(8),
            child: const Icon(
              Icons.close_rounded,
              size: 14,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
