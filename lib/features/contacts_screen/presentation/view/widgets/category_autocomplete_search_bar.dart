import 'dart:async';

import 'package:flutter/material.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/services/directory_category_service.dart';

/// Google Maps-style live autocomplete category search bar wired to
/// `GET /api/v1/categories` and `POST /api/v1/categories/suggest`.
class CategoryAutocompleteSearchBar extends StatefulWidget {
  final String? initialValue;
  final String hintText;
  final bool isDark;
  final List<String> fallbackCategories;
  final ValueChanged<DirectoryCategoryItem> onSelected;
  final VoidCallback? onCleared;
  final ValueChanged<String>? onQueryChanged;
  final bool showSuggestionsOnlyWhenQuery;

  const CategoryAutocompleteSearchBar({
    super.key,
    this.initialValue,
    this.hintText = 'Search business or professional category...',
    this.isDark = false,
    this.fallbackCategories = const <String>[],
    required this.onSelected,
    this.onCleared,
    this.onQueryChanged,
    this.showSuggestionsOnlyWhenQuery = true,
  });

  @override
  State<CategoryAutocompleteSearchBar> createState() =>
      _CategoryAutocompleteSearchBarState();
}

class _CategoryAutocompleteSearchBarState
    extends State<CategoryAutocompleteSearchBar> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  Timer? _debounce;

  List<DirectoryCategoryItem> _allItems = const [];
  List<DirectoryCategoryItem> _matches = const [];
  String _debouncedQuery = '';
  bool _isLoading = false;
  bool _isFocused = false;
  bool _showDropdown = false;
  bool _isSuggesting = false;
  String? _suggestMessage;

  @override
  void initState() {
    super.initState();
    if ((widget.initialValue ?? '').trim().isNotEmpty) {
      _controller.text = widget.initialValue!.trim();
    }
    _focusNode.addListener(_onFocusChange);
    _loadCategories();
  }

  @override
  void didUpdateWidget(covariant CategoryAutocompleteSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextInitial = (widget.initialValue ?? '').trim();
    final oldInitial = (oldWidget.initialValue ?? '').trim();
    if (nextInitial != oldInitial && nextInitial != _controller.text.trim()) {
      _controller.text = nextInitial;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!mounted) return;
    setState(() {
      _isFocused = _focusNode.hasFocus;
      if (!_isFocused) {
        _showDropdown = false;
      } else if (!widget.showSuggestionsOnlyWhenQuery ||
          _controller.text.trim().isNotEmpty) {
        _showDropdown = true;
        _applyFilter(_controller.text);
      }
    });
  }

  Future<void> _loadCategories() async {
    final cached = DirectoryCategoryService.instance.cachedPayload;
    if (cached != null) {
      _allItems = cached.allCategories;
      _applyFilter(_controller.text);
      return;
    }

    setState(() => _isLoading = true);
    try {
      final payload = await DirectoryCategoryService.instance.fetchCategories();
      if (!mounted) return;
      setState(() {
        _allItems = payload.allCategories;
        _isLoading = false;
      });
      _applyFilter(_controller.text);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _allItems = [
          for (int i = 0; i < widget.fallbackCategories.length; i++)
            DirectoryCategoryItem(
              id: -(i + 1),
              level: 1,
              name: widget.fallbackCategories[i],
              slug: widget.fallbackCategories[i].toLowerCase(),
            ),
        ];
        _isLoading = false;
      });
      _applyFilter(_controller.text);
    }
  }

  void _onTextChanged(String value) {
    widget.onQueryChanged?.call(value);
    setState(() {
      _suggestMessage = null;
      _showDropdown = value.trim().isNotEmpty ||
          (!widget.showSuggestionsOnlyWhenQuery && _isFocused);
    });

    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      _applyFilter(value);
    });
  }

  void _applyFilter(String rawQuery) {
    final q = rawQuery.trim().toLowerCase();
    final List<DirectoryCategoryItem> filtered;
    if (q.isEmpty) {
      filtered = _allItems.take(25).toList();
    } else {
      final startsWithMatches = <DirectoryCategoryItem>[];
      final containsMatches = <DirectoryCategoryItem>[];

      for (final item in _allItems) {
        final nameLower = item.name.toLowerCase();
        final parentLower = (item.parentName ?? '').toLowerCase();
        if (nameLower.startsWith(q)) {
          startsWithMatches.add(item);
        } else if (nameLower.contains(q) || parentLower.contains(q)) {
          containsMatches.add(item);
        }
      }
      filtered = [...startsWithMatches, ...containsMatches].take(40).toList();
    }

    if (!mounted) return;
    setState(() {
      _debouncedQuery = rawQuery.trim();
      _matches = filtered;
    });
  }

  void _handleSelect(DirectoryCategoryItem item) {
    _debounce?.cancel();
    _controller.text = item.name;
    _controller.selection = TextSelection.collapsed(offset: item.name.length);
    _focusNode.unfocus();
    setState(() {
      _showDropdown = false;
      _suggestMessage = null;
    });
    widget.onSelected(item);
  }

  void _handleClear() {
    _debounce?.cancel();
    _controller.clear();
    setState(() {
      _debouncedQuery = '';
      _matches = widget.showSuggestionsOnlyWhenQuery ? const [] : _allItems.take(25).toList();
      _showDropdown = !widget.showSuggestionsOnlyWhenQuery && _isFocused;
      _suggestMessage = null;
    });
    widget.onQueryChanged?.call('');
    widget.onCleared?.call();
  }

  Future<void> _handleSuggestCategory() async {
    final name = _controller.text.trim();
    if (name.isEmpty || _isSuggesting) return;

    setState(() {
      _isSuggesting = true;
      _suggestMessage = null;
    });

    try {
      await DirectoryCategoryService.instance.suggestCategory(
        suggestedName: name,
      );
      if (!mounted) return;
      _focusNode.unfocus();
      setState(() {
        _isSuggesting = false;
        _suggestMessage = 'Suggested "$name" for admin review.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSuggesting = false;
        _suggestMessage = 'Unable to submit suggestion right now.';
      });
    }
  }

  Widget _buildHighlightedText(
    String text,
    String query,
    Color textColor,
    TextStyle baseStyle,
  ) {
    final q = query.trim();
    if (q.isEmpty) {
      return Text(text, style: baseStyle.copyWith(color: textColor));
    }

    final lowerText = text.toLowerCase();
    final lowerQ = q.toLowerCase();
    final startIdx = lowerText.indexOf(lowerQ);
    if (startIdx < 0) {
      return Text(text, style: baseStyle.copyWith(color: textColor));
    }

    final endIdx = startIdx + q.length;
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: baseStyle.copyWith(color: textColor),
        children: [
          if (startIdx > 0) TextSpan(text: text.substring(0, startIdx)),
          TextSpan(
            text: text.substring(startIdx, endIdx),
            style: baseStyle.copyWith(
              color: AppColors.primaryRed,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (endIdx < text.length) TextSpan(text: text.substring(endIdx)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textColor = widget.isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        widget.isDark ? Colors.grey.shade400 : const Color(0xFF64748B);
    final cardBg = widget.isDark ? const Color(0xFF1E233A) : Colors.white;
    final borderColor = widget.isDark
        ? Colors.white.withValues(alpha: 0.14)
        : const Color(0xFFE2E8F0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          focusNode: _focusNode,
          onChanged: _onTextChanged,
          style: AppFonts.poppins(fontSize: 13.5, color: textColor),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: widget.hintText,
            hintStyle: AppFonts.poppins(fontSize: 13, color: mutedColor),
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _isLoading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : (_controller.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close_rounded, size: 19),
                        onPressed: _handleClear,
                      )
                    : null),
            filled: true,
            fillColor: widget.isDark
                ? Colors.white.withValues(alpha: 0.06)
                : const Color(0xFFF8FAFC),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide:
                  const BorderSide(color: AppColors.primaryRed, width: 1.4),
            ),
          ),
        ),
        if (_suggestMessage != null) ...[
          const SizedBox(height: 6),
          Text(
            _suggestMessage!,
            style: AppFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF047857),
            ),
          ),
        ],
        if (_showDropdown) ...[
          const SizedBox(height: 6),
          Material(
            color: cardBg,
            elevation: 6,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: Container(
              constraints: const BoxConstraints(maxHeight: 280),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
              ),
              child: _matches.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'No matching category found',
                            style: AppFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (_debouncedQuery.isNotEmpty)
                            OutlinedButton.icon(
                              onPressed: _isSuggesting
                                  ? null
                                  : _handleSuggestCategory,
                              icon: _isSuggesting
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.add_circle_outline_rounded,
                                      size: 17,
                                    ),
                              label: Text(
                                'Suggest "$_debouncedQuery"',
                                style: AppFonts.poppins(
                                  fontSize: 12.5,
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
                        ],
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: _matches.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        color: borderColor.withValues(alpha: 0.6),
                      ),
                      itemBuilder: (context, index) {
                        final item = _matches[index];
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            item.isSubcategory
                                ? Icons.subdirectory_arrow_right_rounded
                                : Icons.category_rounded,
                            size: 18,
                            color: item.isSubcategory
                                ? mutedColor
                                : AppColors.primaryRed,
                          ),
                          title: _buildHighlightedText(
                            item.name,
                            _debouncedQuery,
                            textColor,
                            AppFonts.poppins(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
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
                          trailing: Container(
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
                          onTap: () => _handleSelect(item),
                        );
                      },
                    ),
            ),
          ),
        ],
      ],
    );
  }
}
