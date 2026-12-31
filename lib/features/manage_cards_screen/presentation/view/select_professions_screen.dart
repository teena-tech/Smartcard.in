import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/services/profession_service.dart';

/// Multi-select full-screen 'Select Professions' page with smooth page transition,
/// debounced backend/client search, selected red chips, category grouping,
/// and strict 2-3 selection validation.
class SelectProfessionsScreen extends ConsumerStatefulWidget {
  final int cardKey;
  final List<ProfessionItem>? initialSelected;
  final bool autoFocusSearch;
  final ValueChanged<List<ProfessionItem>>? onConfirmed;

  const SelectProfessionsScreen({
    super.key,
    required this.cardKey,
    this.initialSelected,
    this.autoFocusSearch = false,
    this.onConfirmed,
  });

  /// Smooth slide-up + scale + fade PageRouteBuilder transition from Manage Card.
  static Future<List<ProfessionItem>?> open(
    BuildContext context, {
    required int cardKey,
    List<ProfessionItem>? initialSelected,
    bool autoFocusSearch = false,
    ValueChanged<List<ProfessionItem>>? onConfirmed,
  }) {
    return Navigator.of(context).push<List<ProfessionItem>>(
      PageRouteBuilder<List<ProfessionItem>>(
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (context, animation, secondaryAnimation) =>
            SelectProfessionsScreen(
          cardKey: cardKey,
          initialSelected: initialSelected,
          autoFocusSearch: autoFocusSearch,
          onConfirmed: onConfirmed,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final slideAnim = Tween<Offset>(
            begin: const Offset(0, 0.08),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
          );
          final fadeAnim = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOut,
          );
          final scaleAnim = Tween<double>(
            begin: 0.975,
            end: 1.0,
          ).animate(
            CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
          );

          return FadeTransition(
            opacity: fadeAnim,
            child: SlideTransition(
              position: slideAnim,
              child: ScaleTransition(
                scale: scaleAnim,
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  ConsumerState<SelectProfessionsScreen> createState() =>
      _SelectProfessionsScreenState();
}

class _SelectProfessionsScreenState
    extends ConsumerState<SelectProfessionsScreen> {
  static const Color _themeRed = Color(0xFFD31919);
  static const Color _offWhiteBg = Color(0xFFFAFAFA);

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  Timer? _searchDebounce;
  Timer? _successPopTimer;

  late List<ProfessionItem> _selected;
  String _searchQuery = '';
  bool _isSaving = false;
  bool _saveSuccess = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.initialSelected ??
        ref.read(cardProfessionsProvider).professionsForKey(widget.cardKey);
    _selected = existing.take(kMaxProfessionsSelection).toList();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final profState = ref.read(cardProfessionsProvider);
      if (profState.catalog.isEmpty && !profState.isLoadingCatalog) {
        ref.read(cardProfessionsProvider.notifier).loadCatalog();
      }
      if (widget.autoFocusSearch) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _successPopTimer?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool _isItemSelected(ProfessionItem item) {
    return _selected.any(
      (s) =>
          (item.id > 0 && s.id == item.id) ||
          s.name.toLowerCase() == item.name.toLowerCase(),
    );
  }

  void _showSnackBarMessage(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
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

  void _toggleProfession(ProfessionItem item) {
    if (_isSaving || _saveSuccess) return;

    setState(() {
      if (_isItemSelected(item)) {
        _selected.removeWhere(
          (s) =>
              (item.id > 0 && s.id == item.id) ||
              s.name.toLowerCase() == item.name.toLowerCase(),
        );
      } else {
        if (_selected.length >= kMaxProfessionsSelection) {
          _showSnackBarMessage(
            'You can select a maximum of $kMaxProfessionsSelection professions',
          );
          return;
        }
        _selected = [
          ..._selected,
          item.copyWith(position: _selected.length + 1),
        ];
      }
    });
  }

  void _removeSelected(ProfessionItem item) {
    if (_isSaving || _saveSuccess) return;
    setState(() {
      _selected.removeWhere(
        (s) =>
            (item.id > 0 && s.id == item.id) ||
            s.name.toLowerCase() == item.name.toLowerCase(),
      );
    });
  }

  void _onSearchChanged(String raw) {
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      final clean = raw.trim();
      setState(() => _searchQuery = clean);
      // Dynamically query backend catalog when catalog is loaded from server or search fails client match
      if (clean.isEmpty) {
        final state = ref.read(cardProfessionsProvider);
        if (state.catalog.isEmpty) {
          ref.read(cardProfessionsProvider.notifier).loadCatalog();
        }
      }
    });
  }

  Future<void> _confirmAndSave() async {
    if (_isSaving || _saveSuccess) return;
    if (_selected.length < kMinProfessionsSelection) {
      _showSnackBarMessage(
        'Please select at least $kMinProfessionsSelection professions',
        isError: true,
      );
      return;
    }

    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _isSaving = true);

    final res = await ref
        .read(cardProfessionsProvider.notifier)
        .saveProfessionsForCard(widget.cardKey, _selected);

    if (!mounted) return;

    if (!res.success) {
      setState(() => _isSaving = false);
      _showSnackBarMessage(
        res.error ?? 'Failed to save professions. Please try again.',
        isError: true,
      );
      return;
    }

    setState(() {
      _isSaving = false;
      _saveSuccess = true;
    });
    widget.onConfirmed?.call(res.saved);

    _successPopTimer?.cancel();
    _successPopTimer = Timer(const Duration(milliseconds: 360), () {
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop(res.saved);
      }
    });
  }

  List<_ProfessionListEntry> _buildCategorizedEntries(
    List<ProfessionItem> catalog,
  ) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      final filtered = catalog.where((item) {
        return item.name.toLowerCase().contains(q) ||
            item.category.toLowerCase().contains(q) ||
            (item.subtitle ?? '').toLowerCase().contains(q) ||
            (item.directoryCategoryName ?? '').toLowerCase().contains(q);
      }).toList();

      if (filtered.isEmpty) return const [];
      return [
        _ProfessionListEntry.header(
          'Matching Professions (${filtered.length})',
          Icons.manage_search_rounded,
        ),
        for (final item in filtered) _ProfessionListEntry.item(item),
      ];
    }

    final popular = catalog.where((p) => p.sortOrder >= 1 && p.sortOrder <= 9).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final popularIds = popular.map((e) => e.id).toSet();

    final entries = <_ProfessionListEntry>[];
    if (popular.isNotEmpty) {
      entries.add(
        const _ProfessionListEntry.header(
          'Popular Professions',
          Icons.star_outline_rounded,
        ),
      );
      for (final item in popular) {
        entries.add(_ProfessionListEntry.item(item));
      }
    }

    final grouped = <String, List<ProfessionItem>>{};
    for (final item in catalog) {
      if (popularIds.contains(item.id)) continue;
      grouped.putIfAbsent(item.category, () => <ProfessionItem>[]).add(item);
    }

    for (final entry in grouped.entries) {
      entries.add(
        _ProfessionListEntry.header(
          entry.key,
          entry.value.first.iconData,
        ),
      );
      for (final item in entry.value) {
        entries.add(_ProfessionListEntry.item(item));
      }
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final profState = ref.watch(cardProfessionsProvider);
    final catalog = profState.catalog;
    final selectedCount = _selected.length;
    final bool canConfirm =
        selectedCount >= kMinProfessionsSelection &&
        selectedCount <= kMaxProfessionsSelection;

    final entries = _buildCategorizedEntries(catalog);

    return Scaffold(
      backgroundColor: _offWhiteBg,
      bottomNavigationBar: _buildBottomStickyBar(selectedCount, canConfirm),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopHeader(selectedCount, canConfirm),
            _buildSearchAndSelectedArea(selectedCount),
            Expanded(
              child: _buildBodyList(profState, entries),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHeader(int selectedCount, bool canConfirm) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 8, 10, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          IconButton(
            key: const ValueKey<String>('select_professions_back_btn'),
            onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: Color(0xFF1E293B),
              size: 23,
            ),
            tooltip: 'Back',
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Select Professions',
                  textAlign: TextAlign.center,
                  style: AppFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Select 2 to 3 professions that fit you (Max 3)',
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            key: const ValueKey<String>('select_professions_done_btn'),
            onPressed: _isSaving ? null : _confirmAndSave,
            style: TextButton.styleFrom(
              foregroundColor:
                  canConfirm ? _themeRed : const Color(0xFF94A3B8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              minimumSize: const Size(52, 36),
            ),
            child: Text(
              'Done',
              style: AppFonts.poppins(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: canConfirm ? _themeRed : const Color(0xFF94A3B8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndSelectedArea(int selectedCount) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey<String>('select_professions_search_field'),
            controller: _searchController,
            focusNode: _searchFocusNode,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            style: AppFonts.poppins(
              fontSize: 13.5,
              color: const Color(0xFF0F172A),
            ),
            decoration: InputDecoration(
              hintText:
                  'Search professions (e.g. Developer, Doctor, Designer)',
              hintStyle: AppFonts.poppins(
                fontSize: 13,
                color: const Color(0xFF94A3B8),
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 20,
                color: Color(0xFF64748B),
              ),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 19),
                      color: const Color(0xFF64748B),
                      onPressed: () {
                        _searchDebounce?.cancel();
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _themeRed, width: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                'Selected ($selectedCount/$kMaxProfessionsSelection):',
                style: AppFonts.poppins(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF334155),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: selectedCount >= kMinProfessionsSelection
                      ? _themeRed.withValues(alpha: 0.1)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: selectedCount >= kMinProfessionsSelection
                        ? _themeRed.withValues(alpha: 0.3)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Text(
                  'Selected ($selectedCount of $kMaxProfessionsSelection)',
                  style: AppFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: selectedCount >= kMinProfessionsSelection
                        ? _themeRed
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: _selected.isEmpty
                ? Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Text(
                      'Tap 2 to 3 professions below to add them to your card.',
                      style: AppFonts.poppins(
                        fontSize: 12,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (int i = 0; i < _selected.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          _SelectedProfessionChip(
                            item: _selected[i],
                            onRemove: () => _removeSelected(_selected[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildBodyList(
    CardProfessionsState profState,
    List<_ProfessionListEntry> entries,
  ) {
    if (profState.isLoadingCatalog && profState.catalog.isEmpty) {
      return const _ProfessionsShimmerList();
    }

    if (profState.catalogError != null && profState.catalog.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 46,
                color: _themeRed,
              ),
              const SizedBox(height: 12),
              Text(
                'Could not load professions',
                style: AppFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                profState.catalogError!,
                textAlign: TextAlign.center,
                style: AppFonts.poppins(
                  fontSize: 12.5,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => ref
                    .read(cardProfessionsProvider.notifier)
                    .loadCatalog(forceRefresh: true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _themeRed,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 11,
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  'Retry',
                  style: AppFonts.poppins(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.search_off_rounded,
                size: 42,
                color: Color(0xFF94A3B8),
              ),
              const SizedBox(height: 10),
              Text(
                'No professions match "$_searchQuery"',
                textAlign: TextAlign.center,
                style: AppFonts.poppins(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () {
                  _searchDebounce?.cancel();
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: _themeRed,
                  side: const BorderSide(color: _themeRed),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  'Clear search',
                  style: AppFonts.poppins(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        if (entry.headerTitle != null) {
          return Padding(
            padding: EdgeInsets.only(top: index == 0 ? 2 : 16, bottom: 8),
            child: Row(
              children: [
                Icon(
                  entry.headerIcon ?? Icons.category_outlined,
                  size: 15,
                  color: _themeRed,
                ),
                const SizedBox(width: 6),
                Text(
                  entry.headerTitle!.toUpperCase(),
                  style: AppFonts.poppins(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: const Color(0xFF475569),
                  ),
                ),
              ],
            ),
          );
        }

        final item = entry.profession!;
        final selected = _isItemSelected(item);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _ProfessionOptionTile(
            key: ValueKey<String>('profession_option_${item.id}'),
            item: item,
            isSelected: selected,
            onTap: () => _toggleProfession(item),
          ),
        );
      },
    );
  }

  Widget _buildBottomStickyBar(int selectedCount, bool canConfirm) {
    final String buttonLabel;
    if (_saveSuccess) {
      buttonLabel = 'Professions Saved!';
    } else if (_isSaving) {
      buttonLabel = 'Saving Professions...';
    } else if (selectedCount < kMinProfessionsSelection) {
      buttonLabel =
          'Select at least $kMinProfessionsSelection professions ($selectedCount/$kMaxProfessionsSelection)';
    } else {
      buttonLabel = 'Confirm Professions ($selectedCount Selected)';
    }

    final Color bgColor = _saveSuccess
        ? const Color(0xFF16A34A)
        : (canConfirm ? _themeRed : const Color(0xFFE2E8F0));

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.paddingOf(context).bottom + 12,
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        height: 52,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          boxShadow: (canConfirm && !_isSaving)
              ? [
                  BoxShadow(
                    color: (_saveSuccess
                            ? const Color(0xFF16A34A)
                            : _themeRed)
                        .withValues(alpha: 0.28),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey<String>('select_professions_confirm_btn'),
            onTap: (canConfirm && !_isSaving && !_saveSuccess)
                ? _confirmAndSave
                : null,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_isSaving) ...[
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ] else if (_saveSuccess) ...[
                    const Icon(
                      Icons.check_circle_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        buttonLabel,
                        maxLines: 1,
                        style: AppFonts.poppins(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: (canConfirm || _saveSuccess)
                              ? Colors.white
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectedProfessionChip extends StatelessWidget {
  final ProfessionItem item;
  final VoidCallback onRemove;

  const _SelectedProfessionChip({
    required this.item,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
      decoration: BoxDecoration(
        color: const Color(0xFFD31919),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFD31919).withValues(alpha: 0.2),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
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
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.poppins(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: onRemove,
            borderRadius: BorderRadius.circular(12),
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: Icon(
                Icons.close_rounded,
                size: 15,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfessionOptionTile extends StatelessWidget {
  final ProfessionItem item;
  final bool isSelected;
  final VoidCallback onTap;

  const _ProfessionOptionTile({
    super.key,
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFD31919);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 190),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: isSelected ? const Color(0xFFFFF5F5) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelected ? red : const Color(0xFFE5E7EB),
          width: isSelected ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isSelected ? 0.04 : 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 190),
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? red.withValues(alpha: 0.12)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    item.iconData,
                    size: 20,
                    color: isSelected ? red : const Color(0xFF475569),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.poppins(
                          fontSize: 14,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      if ((item.subtitle ?? '').isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.poppins(
                            fontSize: 11.5,
                            color: const Color(0xFF64748B),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 190),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? red : Colors.transparent,
                    border: Border.all(
                      color: isSelected ? red : const Color(0xFFCBD5E1),
                      width: 1.8,
                    ),
                  ),
                  child: isSelected
                      ? const Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: Colors.white,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfessionListEntry {
  final String? headerTitle;
  final IconData? headerIcon;
  final ProfessionItem? profession;

  const _ProfessionListEntry.header(this.headerTitle, this.headerIcon)
      : profession = null;

  const _ProfessionListEntry.item(this.profession)
      : headerTitle = null,
        headerIcon = null;
}

class _ProfessionsShimmerList extends StatefulWidget {
  const _ProfessionsShimmerList();

  @override
  State<_ProfessionsShimmerList> createState() =>
      _ProfessionsShimmerListState();
}

class _ProfessionsShimmerListState extends State<_ProfessionsShimmerList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final alpha = 0.35 + (_controller.value * 0.45);
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          itemCount: 7,
          itemBuilder: (_, _) => Container(
            height: 68,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Color.fromRGBO(226, 232, 240, alpha),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 150,
                        height: 13,
                        decoration: BoxDecoration(
                          color: Color.fromRGBO(226, 232, 240, alpha),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: 220,
                        height: 10,
                        decoration: BoxDecoration(
                          color: Color.fromRGBO(241, 245, 249, alpha),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color.fromRGBO(226, 232, 240, alpha),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
