import 'package:flutter/material.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/services/directory_category_service.dart';
import 'package:smartcard_flutter/features/contacts_screen/presentation/viewmodel/nearby_directory_viewmodel.dart';

/// Opens a responsive, searchable category selection modal/dialog.
///
/// Reused by both the Dashboard directory filter and Profile Settings'
/// card search category selector.
Future<({bool cleared, String? value})?> showDirectoryCategoryPickerModal({
  required BuildContext context,
  required List<String> categories,
  String? selectedCategory,
  String title = 'Select Category',
  String clearLabel = 'All Categories',
  bool showClearOption = true,
  bool isDark = false,
  ValueChanged<DirectoryCategoryItem>? onCategoryItemSelected,
}) async {
  final bool isWide = MediaQuery.sizeOf(context).width >= 720;
  if (isWide) {
    return showDialog<({bool cleared, String? value})>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 520,
            maxHeight: 640,
          ),
          child: DirectoryCategoryPickerModalContent(
            categories: categories,
            selectedCategory: selectedCategory,
            title: title,
            clearLabel: clearLabel,
            showClearOption: showClearOption,
            isDark: isDark,
            onCategoryItemSelected: onCategoryItemSelected,
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<({bool cleared, String? value})>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => FractionallySizedBox(
      heightFactor: 0.78,
      child: DirectoryCategoryPickerModalContent(
        categories: categories,
        selectedCategory: selectedCategory,
        title: title,
        clearLabel: clearLabel,
        showClearOption: showClearOption,
        isDark: isDark,
        onCategoryItemSelected: onCategoryItemSelected,
      ),
    ),
  );
}

class DirectoryCategoryPickerModalContent extends StatefulWidget {
  final List<String> categories;
  final String? selectedCategory;
  final String title;
  final String clearLabel;
  final bool showClearOption;
  final bool isDark;
  final ValueChanged<DirectoryCategoryItem>? onCategoryItemSelected;

  const DirectoryCategoryPickerModalContent({
    super.key,
    required this.categories,
    required this.selectedCategory,
    this.title = 'Select Category',
    this.clearLabel = 'All Categories',
    this.showClearOption = true,
    this.isDark = false,
    this.onCategoryItemSelected,
  });

  @override
  State<DirectoryCategoryPickerModalContent> createState() =>
      _DirectoryCategoryPickerModalContentState();
}

class _DirectoryCategoryPickerModalContentState
    extends State<DirectoryCategoryPickerModalContent> {
  final TextEditingController _filterCtrl = TextEditingController();
  String _query = '';
  List<DirectoryCategoryItem> _apiItems = const [];
  bool _isLoadingApi = false;
  bool _isSuggesting = false;
  String? _suggestFeedback;

  @override
  void initState() {
    super.initState();
    _loadApiCategories();
  }

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadApiCategories() async {
    final cached = DirectoryCategoryService.instance.cachedPayload;
    if (cached != null && cached.allCategories.isNotEmpty) {
      _apiItems = cached.allCategories;
      return;
    }

    setState(() => _isLoadingApi = true);
    try {
      final payload = await DirectoryCategoryService.instance.fetchCategories();
      if (!mounted) return;
      setState(() {
        _apiItems = payload.allCategories;
        _isLoadingApi = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingApi = false);
    }
  }

  List<DirectoryCategoryItem> get _effectiveItems {
    if (_apiItems.isNotEmpty) {
      return _apiItems;
    }
    return [
      for (int i = 0; i < widget.categories.length; i++)
        DirectoryCategoryItem(
          id: -(i + 1),
          level: 1,
          name: widget.categories[i],
          slug: widget.categories[i].toLowerCase(),
        ),
    ];
  }

  void _onSearchChanged(String val) {
    setState(() {
      _query = val;
      _suggestFeedback = null;
    });
  }

  Future<void> _suggestMissingCategory() async {
    final name = _query.trim();
    if (name.isEmpty || _isSuggesting) return;

    setState(() {
      _isSuggesting = true;
      _suggestFeedback = null;
    });
    try {
      await DirectoryCategoryService.instance.suggestCategory(
        suggestedName: name,
      );
      if (!mounted) return;
      setState(() {
        _isSuggesting = false;
        _suggestFeedback = 'Submitted "$name" for admin approval.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSuggesting = false;
        _suggestFeedback = 'Could not submit suggestion. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final items = _effectiveItems;
    final filtered = q.isEmpty
        ? items
        : items
            .where((item) =>
                item.name.toLowerCase().contains(q) ||
                (item.parentName ?? '').toLowerCase().contains(q))
            .toList();

    final surfaceColor =
        widget.isDark ? const Color(0xFF1A1F28) : Colors.white;
    final textColor = widget.isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        widget.isDark ? Colors.grey.shade400 : const Color(0xFF64748B);
    final bool includeClearTile = widget.showClearOption && q.isEmpty;

    return Material(
      color: surfaceColor,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(24),
        bottom: Radius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.category_rounded,
                    size: 20,
                    color: AppColors.primaryRed,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${widget.title} (${items.length})',
                      style: AppFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                  ),
                  if (widget.showClearOption)
                    TextButton(
                      onPressed: () => Navigator.of(context)
                          .pop((cleared: true, value: null)),
                      child: Text(
                        widget.clearLabel,
                        style: AppFonts.poppins(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryRed,
                        ),
                      ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _filterCtrl,
                style: AppFonts.poppins(fontSize: 13.5, color: textColor),
                decoration: InputDecoration(
                  hintText: 'Search categories or subcategories...',
                  hintStyle: AppFonts.poppins(
                    fontSize: 13,
                    color: Colors.grey[500],
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, size: 19),
                  suffixIcon: _isLoadingApi
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : (_filterCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _filterCtrl.clear();
                                setState(() {
                                  _query = '';
                                  _suggestFeedback = null;
                                });
                              },
                            )
                          : null),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  filled: true,
                  fillColor: widget.isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: Colors.grey.withValues(alpha: 0.25),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: Colors.grey.withValues(alpha: 0.25),
                    ),
                  ),
                ),
                onChanged: _onSearchChanged,
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'No matching category found',
                              style: AppFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 10),
                            if (_query.trim().isNotEmpty)
                              OutlinedButton.icon(
                                onPressed: _isSuggesting
                                    ? null
                                    : _suggestMissingCategory,
                                icon: _isSuggesting
                                    ? const SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.add_circle_outline_rounded,
                                        size: 18,
                                      ),
                                label: Text(
                                  'Suggest "${_query.trim()}"',
                                  style: AppFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.primaryRed,
                                  side: const BorderSide(
                                    color: AppColors.primaryRed,
                                  ),
                                ),
                              ),
                            if (_suggestFeedback != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                _suggestFeedback!,
                                textAlign: TextAlign.center,
                                style: AppFonts.poppins(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF047857),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      itemCount: filtered.length + (includeClearTile ? 1 : 0),
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        color: Colors.grey.withValues(alpha: 0.14),
                      ),
                      itemBuilder: (context, index) {
                        if (includeClearTile && index == 0) {
                          final isAllSelected =
                              widget.selectedCategory == null ||
                                  widget.selectedCategory!.trim().isEmpty;
                          return ListTile(
                            dense: true,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            selected: isAllSelected,
                            selectedTileColor:
                                AppColors.primaryRed.withValues(alpha: 0.08),
                            leading: Icon(
                              Icons.apps_rounded,
                              size: 20,
                              color: isAllSelected
                                  ? AppColors.primaryRed
                                  : Colors.grey[600],
                            ),
                            title: Text(
                              widget.clearLabel,
                              style: AppFonts.poppins(
                                fontSize: 14,
                                fontWeight: isAllSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isAllSelected
                                    ? AppColors.primaryRed
                                    : textColor,
                              ),
                            ),
                            trailing: isAllSelected
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    size: 20,
                                    color: AppColors.primaryRed,
                                  )
                                : null,
                            onTap: () => Navigator.of(context)
                                .pop((cleared: true, value: null)),
                          );
                        }

                        final item =
                            filtered[includeClearTile ? index - 1 : index];
                        final isSmartCardOption = item.name.trim().toLowerCase() ==
                            kSmartCardMemberCategory.toLowerCase();
                        final isSelected = widget.selectedCategory
                                ?.trim()
                                .toLowerCase() ==
                            item.name.toLowerCase();

                        return ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          selected: isSelected,
                          selectedTileColor:
                              AppColors.primaryRed.withValues(alpha: 0.08),
                          leading: Icon(
                            isSmartCardOption
                                ? Icons.verified_rounded
                                : (item.isSubcategory
                                    ? Icons.subdirectory_arrow_right_rounded
                                    : Icons.category_rounded),
                            size: 19,
                            color: (isSelected ||
                                    isSmartCardOption ||
                                    item.isMainCategory)
                                ? AppColors.primaryRed
                                : Colors.grey[600],
                          ),
                          title: Text(
                            item.name,
                            softWrap: true,
                            style: AppFonts.poppins(
                              fontSize: 14,
                              fontWeight: (isSelected || isSmartCardOption)
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? AppColors.primaryRed
                                  : textColor,
                            ),
                          ),
                          subtitle: item.parentName != null
                              ? Text(
                                  item.parentName!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.poppins(
                                    fontSize: 11.5,
                                    color: mutedColor,
                                  ),
                                )
                              : null,
                          trailing: isSelected
                              ? const Icon(
                                  Icons.check_circle_rounded,
                                  size: 20,
                                  color: AppColors.primaryRed,
                                )
                              : Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryRed.withValues(
                                      alpha: item.isMainCategory ? 0.12 : 0.06,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    item.isMainCategory ? 'Main' : 'Sub',
                                    style: AppFonts.poppins(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primaryRed,
                                    ),
                                  ),
                                ),
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            widget.onCategoryItemSelected?.call(item);
                            Navigator.of(context)
                                .pop((cleared: false, value: item.name));
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
