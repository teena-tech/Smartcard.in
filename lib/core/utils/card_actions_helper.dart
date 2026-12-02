import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/widgets/delete_confirm_dialog.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';

/// Shared helper for confirming and executing card suspension/reactivation
/// and card deletion across Home, MY CARDS, and Manage Card Details.
class CardActionsHelper {
  CardActionsHelper._();

  static int _resolveCardIndex(WidgetRef ref, CardModel card, int? explicitIndex) {
    final cards = ref.read(cardViewModelProvider).cards;
    if (explicitIndex != null && explicitIndex >= 0 && explicitIndex < cards.length) {
      return explicitIndex;
    }
    return cards.indexWhere(
      (c) => c.workProfileId == card.workProfileId && c.cardId == card.cardId,
    );
  }

  /// Prompts the user to confirm suspending or unsuspending [card] and applies it.
  static Future<void> confirmAndToggleSuspension(
    BuildContext context,
    WidgetRef ref, {
    required CardModel card,
    int? cardIndex,
  }) async {
    final isCurrentlySuspended = card.isSuspended;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isCurrentlySuspended ? 'Unsuspend Card' : 'Suspend Card',
          style: AppFonts.poppins(fontWeight: FontWeight.bold),
        ),
        content: Text(
          isCurrentlySuspended
              ? 'Are you sure you want to unsuspend this card? It will become active again.'
              : 'Are you sure you want to suspend this card? It will appear dark/inactive until unsuspended.',
          style: AppFonts.poppins(fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: AppFonts.poppins()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  isCurrentlySuspended ? const Color(0xFF16A34A) : AppColors.primaryRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(
              isCurrentlySuspended ? 'Unsuspend' : 'Suspend',
              style: AppFonts.poppins(fontWeight: FontWeight.w600, color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    final vm = ref.read(cardViewModelProvider.notifier);
    final idx = _resolveCardIndex(ref, card, cardIndex);
    if (idx >= 0) {
      await vm.toggleSuspensionForCardIndex(idx);
    } else {
      await vm.handleToggleSuspension();
    }
  }

  /// Confirms and deletes [card] if eligible; otherwise explains why primary/only cards
  /// cannot be deleted.
  static Future<bool> confirmAndDeleteCard(
    BuildContext context,
    WidgetRef ref, {
    required CardModel card,
    int? cardIndex,
    bool popOnSuccess = false,
  }) async {
    final vm = ref.read(cardViewModelProvider.notifier);
    if (!vm.canDeleteCard(card)) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            'Primary Card',
            style: AppFonts.poppins(fontWeight: FontWeight.bold),
          ),
          content: Text(
            vm.cards.length <= 1
                ? 'Your only card cannot be deleted. You can suspend it instead.'
                : 'Primary card cannot be deleted. Set another card as Primary first, or suspend this card.',
            style: AppFonts.poppins(fontSize: 13.5),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: Text('OK', style: AppFonts.poppins(color: Colors.white)),
            ),
          ],
        ),
      );
      return false;
    }

    final confirmed = await showDeleteConfirmDialog(
      context: context,
      title: 'Delete Card',
      message: 'Are you sure you want to permanently delete "${card.companyName.isNotEmpty ? card.companyName : card.name}"?',
    );
    if (confirmed != true || !context.mounted) return false;

    final idx = _resolveCardIndex(ref, card, cardIndex);
    final deleted = idx >= 0
        ? await vm.deleteCardAtIndex(idx)
        : await vm.handleDeleteCard();

    if (deleted && popOnSuccess && context.mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
    return deleted;
  }
}

/// Shared centered CTA shown over darkened suspended cards on Home and MY CARDS.
class UnsuspendCardButton extends StatelessWidget {
  final VoidCallback onPressed;

  const UnsuspendCardButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        elevation: 8,
      ),
      icon: const Icon(Icons.play_circle_fill, color: Color(0xFF16A34A), size: 20),
      label: Text(
        'UNSUSPEND CARD',
        style: AppFonts.poppins(fontWeight: FontWeight.bold, fontSize: 12.5),
      ),
      onPressed: onPressed,
    );
  }
}
