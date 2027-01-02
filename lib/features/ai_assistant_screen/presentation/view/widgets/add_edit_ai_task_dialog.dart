import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/calendar_conflict_service.dart';

/// Full-featured Manual Add / Edit Schedule Item Modal styled in SmartCard's theme.
/// Supports Fixed Event vs Flexible Todo, 9 categories, 4 recurrences, SmartCard Contact linking,
/// Nag-if-Incomplete toggle, and real-time zero-latency calendar conflict detection with manual override.
class AddEditAiTaskDialog extends ConsumerStatefulWidget {
  final String initialType; // FIXED_EVENT | FLEXIBLE_TODO
  final AiTaskModel? existingTask;
  final int defaultReminderMinutes;
  final LocalConflictMatch? Function(DateTime start, DateTime end, int? excludeTaskId)
      onCheckConflict;
  final Future<void> Function(AiTaskModel task, bool isEdit) onSave;

  const AddEditAiTaskDialog({
    super.key,
    required this.initialType,
    required this.defaultReminderMinutes,
    required this.onCheckConflict,
    required this.onSave,
    this.existingTask,
  });

  static Future<void> show(
    BuildContext context, {
    required String initialType,
    required int defaultReminderMinutes,
    required LocalConflictMatch? Function(DateTime start, DateTime end, int? excludeTaskId)
        onCheckConflict,
    required Future<void> Function(AiTaskModel task, bool isEdit) onSave,
    AiTaskModel? existingTask,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddEditAiTaskDialog(
        initialType: initialType,
        existingTask: existingTask,
        defaultReminderMinutes: defaultReminderMinutes,
        onCheckConflict: onCheckConflict,
        onSave: onSave,
      ),
    );
  }

  @override
  ConsumerState<AddEditAiTaskDialog> createState() => _AddEditAiTaskDialogState();
}

class _AddEditAiTaskDialogState extends ConsumerState<AddEditAiTaskDialog> {
  static const List<({String code, String label})> _categories = [
    (code: 'GENERAL', label: 'General'),
    (code: 'BUSINESS', label: 'Business'),
    (code: 'PERSONAL', label: 'Personal'),
    (code: 'FINANCE', label: 'Finance'),
    (code: 'TRAVEL', label: 'Travel'),
    (code: 'SHOPPING', label: 'Shopping'),
    (code: 'HEALTH', label: 'Health'),
    (code: 'PROJECT', label: 'Project'),
    (code: 'FOLLOW_UP', label: 'Follow-up'),
  ];

  static const List<({String code, String label})> _recurrences = [
    (code: 'NONE', label: 'None'),
    (code: 'DAILY', label: 'Daily'),
    (code: 'WEEKLY', label: 'Weekly'),
    (code: 'MONTHLY', label: 'Monthly'),
  ];

  static const List<({String code, String label})> _meetingFormats = [
    (code: 'ONLINE', label: 'Online'),
    (code: 'IN_PERSON', label: 'In-person'),
    (code: 'PHONE', label: 'Phone'),
    (code: 'NONE', label: 'None'),
  ];

  static const List<({String code, String label})> _priorities = [
    (code: 'URGENT', label: 'Urgent'),
    (code: 'HIGH', label: 'High'),
    (code: 'MEDIUM', label: 'Medium'),
    (code: 'LOW', label: 'Low'),
  ];

  static const List<({String code, String label})> _windows = [
    (code: 'MORNING', label: 'Morning'),
    (code: 'AFTERNOON', label: 'Afternoon'),
    (code: 'EVENING', label: 'Evening'),
    (code: 'ANYTIME', label: 'Anytime'),
  ];

  late String _taskType;
  late TextEditingController _titleController;
  late TextEditingController _notesController;
  late TextEditingController _locationController;
  late TextEditingController _participantsController;

  late String _category;
  late String _recurrence;
  late String _meetingFormat;
  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  late int _durationMinutes;
  late int _estimatedMinutes;
  late int _reminderMinutes;
  late bool _nagIfIncomplete;
  late String _priority;
  late String _preferredWindow;
  DateTime? _dueDate;
  late bool _allowOverride;

  int? _linkedContactId;
  int? _linkedCardId;
  String? _linkedContactName;
  String? _linkedContactPhone;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingTask;
    _taskType = existing?.type ?? widget.initialType;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _notesController = TextEditingController(text: existing?.description ?? '');
    _locationController = TextEditingController(text: existing?.location ?? '');
    _participantsController = TextEditingController(text: existing?.participantsText ?? '');

    _category = existing?.category ?? 'GENERAL';
    _recurrence = existing?.recurrence ?? 'NONE';
    _meetingFormat = existing?.meetingFormat ?? 'NONE';

    final now = DateTime.now();
    final defaultStart = existing?.startDatetime ??
        DateTime(now.year, now.month, now.day, now.hour + 1, 0);
    _selectedDate = DateTime(defaultStart.year, defaultStart.month, defaultStart.day);
    _selectedTime = TimeOfDay(hour: defaultStart.hour, minute: defaultStart.minute);

    if (existing?.startDatetime != null && existing?.endDatetime != null) {
      _durationMinutes = existing!.endDatetime!
          .difference(existing.startDatetime!)
          .inMinutes
          .clamp(15, 240);
    } else {
      _durationMinutes = existing?.durationMinutes ?? 30;
    }

    _estimatedMinutes = existing?.estimatedMinutes ?? 30;
    _reminderMinutes = existing?.reminderMinutesBefore ?? widget.defaultReminderMinutes;
    _nagIfIncomplete = existing?.nagIfIncomplete ?? false;
    _priority = existing?.priority ?? 'MEDIUM';
    _preferredWindow = existing?.preferredWindow ?? 'ANYTIME';
    _dueDate = existing?.dueDatetime;
    _allowOverride = existing?.conflictOverridden ?? false;

    _linkedContactId = existing?.linkedContactId;
    _linkedCardId = existing?.linkedCardId;
    _linkedContactName = existing?.linkedContactName;
    _linkedContactPhone = existing?.linkedContactPhone;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _locationController.dispose();
    _participantsController.dispose();
    super.dispose();
  }

  DateTime get _computedStart => DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

  DateTime get _computedEnd => _computedStart.add(Duration(minutes: _durationMinutes));

  int? get _quickDayOffset {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = _selectedDate.difference(today).inDays;
    return (diff >= 0 && diff <= 3) ? diff : null;
  }

  Future<void> _pickCustomDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null && mounted) {
      setState(() => _selectedTime = picked);
    }
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked != null && mounted) {
      setState(() {
        _dueDate = DateTime(picked.year, picked.month, picked.day, 18, 0);
      });
    }
  }

  Future<void> _openSmartCardContactPicker(AppColors colors) async {
    final contactVm = ref.read(contactViewModelProvider.notifier);
    final contactNotifier = ref.read(contactNotifierProvider.notifier);

    final candidates = <_ContactPickItem>[];
    final seenPhones = <String>{};

    for (final c in contactVm.allContacts) {
      final key = c.phone.replaceAll(RegExp(r'\D'), '');
      if (c.name.trim().isEmpty && key.isEmpty) continue;
      if (key.isNotEmpty) seenPhones.add(key);
      candidates.add(_ContactPickItem(
        contactId: int.tryParse(c.id),
        cardId: int.tryParse(c.matchedUserId ?? ''),
        name: c.name.trim().isNotEmpty ? c.name.trim() : c.phone,
        phone: c.phone.trim(),
        subtitle: c.company.trim().isNotEmpty ? c.company.trim() : c.phone.trim(),
        isSmartCard: c.isMatched || (c.matchedUserId ?? '').isNotEmpty,
      ));
    }

    for (final dc in contactNotifier.contacts) {
      final phone = dc.primaryPhone.trim();
      final key = phone.replaceAll(RegExp(r'\D'), '');
      if (key.isNotEmpty && seenPhones.contains(key)) continue;
      if (dc.displayName.trim().isEmpty && phone.isEmpty) continue;
      candidates.add(_ContactPickItem(
        name: dc.displayName.trim().isNotEmpty ? dc.displayName.trim() : phone,
        phone: phone,
        subtitle: (dc.company ?? '').trim().isNotEmpty ? dc.company!.trim() : phone,
        isSmartCard: false,
      ));
    }

    final selected = await showModalBottomSheet<_ContactPickItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _SmartCardContactPickerSheet(
        candidates: candidates,
        colors: colors,
      ),
    );

    if (selected != null && mounted) {
      setState(() {
        _linkedContactId = selected.contactId;
        _linkedCardId = selected.cardId;
        _linkedContactName = selected.name;
        _linkedContactPhone = selected.phone.isNotEmpty ? selected.phone : null;
        final existingText = _participantsController.text.trim();
        if (existingText.isEmpty) {
          _participantsController.text = selected.name;
        } else if (!existingText.toLowerCase().contains(selected.name.toLowerCase())) {
          _participantsController.text = '$existingText, ${selected.name}';
        }
      });
    }
  }

  Future<void> _submit(LocalConflictMatch? liveConflict) async {
    final trimmed = _titleController.text.trim();
    if (trimmed.isEmpty || _isSaving) return;
    if (liveConflict != null && !_allowOverride) return;

    setState(() => _isSaving = true);
    try {
      final existing = widget.existingTask;
      final parsedParticipants = _participantsController.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final AiTaskModel task;
      if (_taskType == 'FIXED_EVENT') {
        task = (existing ?? AiTaskModel(title: trimmed)).copyWith(
          type: 'FIXED_EVENT',
          taskSubtype: existing?.taskSubtype == 'REMINDER' ? 'REMINDER' : 'APPOINTMENT',
          category: _category,
          title: trimmed,
          description: _notesController.text.trim().isNotEmpty
              ? _notesController.text.trim()
              : null,
          startDatetime: _computedStart,
          endDatetime: _computedEnd,
          durationMinutes: _durationMinutes,
          recurrence: _recurrence,
          meetingFormat: _meetingFormat,
          location: _locationController.text.trim().isNotEmpty
              ? _locationController.text.trim()
              : null,
          participants: parsedParticipants,
          reminderMinutesBefore: _reminderMinutes,
          nagIfIncomplete: _nagIfIncomplete,
          linkedContactId: _linkedContactId,
          linkedCardId: _linkedCardId,
          linkedContactName: _linkedContactName,
          linkedContactPhone: _linkedContactPhone,
          conflictOverridden: liveConflict != null ? _allowOverride : false,
          conflictReason: (liveConflict != null && _allowOverride)
              ? 'Overrode overlap with ${liveConflict.conflictingTitle}'
              : null,
          status: existing?.status ?? 'PENDING',
        );
      } else {
        task = (existing ?? AiTaskModel(title: trimmed)).copyWith(
          type: 'FLEXIBLE_TODO',
          taskSubtype: existing?.taskSubtype == 'REMINDER' ? 'REMINDER' : 'TASK',
          category: _category,
          title: trimmed,
          description: _notesController.text.trim().isNotEmpty
              ? _notesController.text.trim()
              : null,
          dueDatetime: _dueDate,
          clearDueDatetime: _dueDate == null,
          priority: _priority,
          preferredWindow: _preferredWindow,
          recurrence: _recurrence,
          estimatedMinutes: _estimatedMinutes,
          nagIfIncomplete: _nagIfIncomplete,
          linkedContactId: _linkedContactId,
          linkedCardId: _linkedCardId,
          linkedContactName: _linkedContactName,
          linkedContactPhone: _linkedContactPhone,
          status: existing?.status ?? 'PENDING',
        );
      }

      await widget.onSave(task, existing != null);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(themeViewModelProvider);
    final colors = themeState.colors;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isEdit = widget.existingTask != null;

    final liveConflict = _taskType == 'FIXED_EVENT'
        ? widget.onCheckConflict(_computedStart, _computedEnd, widget.existingTask?.id)
        : null;

    final timeFmt = DateFormat('h:mm a');
    final dateFmt = DateFormat('EEE, d MMM yyyy');
    final canSave = _titleController.text.trim().isNotEmpty &&
        (liveConflict == null || _allowOverride) &&
        !_isSaving;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.90),
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: colors.border.withValues(alpha: 0.7)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 10, 12),
            decoration: BoxDecoration(
              color: colors.isDark ? colors.section : AppColors.redLight,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(bottom: BorderSide(color: colors.border.withValues(alpha: 0.7))),
            ),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: colors.muted.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.primaryRed.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.event_note_rounded,
                        color: AppColors.primaryRed,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isEdit ? 'Edit Schedule Item' : 'New Schedule Item',
                        style: AppFonts.poppins(
                          color: colors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: colors.muted),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Scrollable Form
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Track Toggle: Fixed Event vs Flexible Todo
                  Row(
                    children: [
                      Expanded(
                        child: _ToggleTrackTile(
                          label: 'Fixed Event',
                          icon: Icons.event_available_rounded,
                          selected: _taskType == 'FIXED_EVENT',
                          colors: colors,
                          onTap: () => setState(() => _taskType = 'FIXED_EVENT'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ToggleTrackTile(
                          label: 'Flexible Todo',
                          icon: Icons.task_alt_rounded,
                          selected: _taskType != 'FIXED_EVENT',
                          colors: colors,
                          onTap: () => setState(() => _taskType = 'FLEXIBLE_TODO'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Title
                  _styledTextField(
                    controller: _titleController,
                    label: 'Title *',
                    hint: _taskType == 'FIXED_EVENT'
                        ? 'e.g. Client Strategy Call'
                        : 'e.g. Review Q3 Proposal',
                    colors: colors,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),

                  // Notes
                  _styledTextField(
                    controller: _notesController,
                    label: 'Notes (optional)',
                    hint: 'Agenda, context, or key talking points...',
                    colors: colors,
                    maxLines: 3,
                  ),
                  const SizedBox(height: 14),

                  // 9 Category Chips
                  _sectionLabel('Category', colors),
                  const SizedBox(height: 6),
                  _horizontalChips(
                    items: _categories,
                    selectedCode: _category,
                    colors: colors,
                    onSelect: (code) => setState(() => _category = code),
                  ),
                  const SizedBox(height: 14),

                  // 4 Recurrence Chips
                  _sectionLabel('Repeat', colors),
                  const SizedBox(height: 6),
                  _horizontalChips(
                    items: _recurrences,
                    selectedCode: _recurrence,
                    colors: colors,
                    onSelect: (code) => setState(() => _recurrence = code),
                  ),
                  const SizedBox(height: 14),

                  if (_taskType == 'FIXED_EVENT') ...[
                    // Day Quick Chips + Custom Date Picker
                    _sectionLabel('Day & Start Time', colors),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final entry in const [
                            (offset: 0, label: 'Today'),
                            (offset: 1, label: 'Tomorrow'),
                            (offset: 2, label: '+2 Days'),
                            (offset: 3, label: '+3 Days'),
                          ]) ...[
                            _choiceChip(
                              label: entry.label,
                              selected: _quickDayOffset == entry.offset,
                              colors: colors,
                              onTap: () {
                                final now = DateTime.now();
                                final base = DateTime(now.year, now.month, now.day)
                                    .add(Duration(days: entry.offset));
                                setState(() => _selectedDate = base);
                              },
                            ),
                            const SizedBox(width: 8),
                          ],
                          ActionChip(
                            avatar: const Icon(
                              Icons.calendar_today_rounded,
                              size: 14,
                              color: AppColors.primaryRed,
                            ),
                            label: Text(
                              _quickDayOffset == null
                                  ? DateFormat('d MMM').format(_selectedDate)
                                  : 'Pick Date',
                              style: AppFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: colors.text,
                              ),
                            ),
                            backgroundColor: colors.panel,
                            side: BorderSide(color: colors.border),
                            onPressed: _pickCustomDate,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Start Time Picker Button
                    InkWell(
                      onTap: _pickStartTime,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: colors.panel,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: colors.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.access_time_rounded,
                              color: AppColors.primaryRed,
                              size: 19,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${dateFmt.format(_selectedDate)} • ${timeFmt.format(_computedStart)} – ${timeFmt.format(_computedEnd)}',
                                style: AppFonts.poppins(
                                  color: colors.text,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              'Change',
                              style: AppFonts.poppins(
                                color: AppColors.primaryRed,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Duration Chips
                    _sectionLabel('Duration', colors),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [15, 30, 45, 60, 90].map((mins) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _choiceChip(
                              label: '${mins}m',
                              selected: _durationMinutes == mins,
                              colors: colors,
                              onTap: () => setState(() => _durationMinutes = mins),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Participants + Link SmartCard Contact Picker
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _sectionLabel('Participants & SmartCard Contact', colors),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.primaryRed,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => _openSmartCardContactPicker(colors),
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 15),
                          label: Text(
                            'Link Contact',
                            style: AppFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if ((_linkedContactName ?? '').isNotEmpty) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: colors.accentSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppColors.primaryRed.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.contact_phone_rounded,
                              size: 15,
                              color: AppColors.primaryRed,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '$_linkedContactName${(_linkedContactPhone ?? '').isNotEmpty ? ' • $_linkedContactPhone' : ''}',
                                style: AppFonts.poppins(
                                  color: colors.text,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            InkWell(
                              onTap: () => setState(() {
                                _linkedContactId = null;
                                _linkedCardId = null;
                                _linkedContactName = null;
                                _linkedContactPhone = null;
                              }),
                              child: Icon(Icons.close_rounded, size: 16, color: colors.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                    _styledTextField(
                      controller: _participantsController,
                      label: 'Participants (optional)',
                      hint: 'e.g. Rajesh, Priya',
                      colors: colors,
                    ),
                    const SizedBox(height: 14),

                    // Meeting Format
                    _sectionLabel('Meeting Format', colors),
                    const SizedBox(height: 6),
                    _horizontalChips(
                      items: _meetingFormats,
                      selectedCode: _meetingFormat,
                      colors: colors,
                      onSelect: (code) => setState(() => _meetingFormat = code),
                    ),
                    const SizedBox(height: 14),

                    // Location or Meet Link
                    _styledTextField(
                      controller: _locationController,
                      label: 'Location or Meet link (optional)',
                      hint: 'e.g. Google Meet / Kochi Office',
                      colors: colors,
                    ),
                    const SizedBox(height: 14),

                    // Call Alert Reminder Lead Time
                    _sectionLabel('Call Alert Reminder Lead Time', colors),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [5, 10, 15, 30].map((lead) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _choiceChip(
                              label: '${lead}m before',
                              selected: _reminderMinutes == lead,
                              colors: colors,
                              onTap: () => setState(() => _reminderMinutes = lead),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Nag if Incomplete Switch
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeTrackColor: AppColors.primaryRed,
                      title: Text(
                        'Nag if incomplete',
                        style: AppFonts.poppins(
                          color: colors.text,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        'Re-remind me if I haven\'t marked this item done',
                        style: AppFonts.poppins(color: colors.muted, fontSize: 11.5),
                      ),
                      value: _nagIfIncomplete,
                      onChanged: (v) => setState(() => _nagIfIncomplete = v),
                    ),

                    // Real-Time Live Conflict Banner & Manual Override Switch
                    if (liveConflict != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.isDark
                              ? AppColors.favoriteGold.withValues(alpha: 0.16)
                              : const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.favoriteGold,
                            width: 1.3,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.warning_amber_rounded,
                                  color: colors.isDark
                                      ? const Color(0xFFFDE68A)
                                      : const Color(0xFFB45309),
                                  size: 19,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Overlaps “${liveConflict.conflictingTitle}”',
                                    style: AppFonts.poppins(
                                      color: colors.isDark
                                          ? const Color(0xFFFDE68A)
                                          : const Color(0xFFB45309),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${liveConflict.sourceLabel} • Next open slot: ${timeFmt.format(liveConflict.suggestedStart)}',
                                    style: AppFonts.poppins(
                                      color: colors.isDark
                                          ? colors.text
                                          : const Color(0xFF78350F),
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppColors.primaryRed,
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _selectedDate = DateTime(
                                        liveConflict.suggestedStart.year,
                                        liveConflict.suggestedStart.month,
                                        liveConflict.suggestedStart.day,
                                      );
                                      _selectedTime = TimeOfDay(
                                        hour: liveConflict.suggestedStart.hour,
                                        minute: liveConflict.suggestedStart.minute,
                                      );
                                      _allowOverride = false;
                                    });
                                  },
                                  child: Text(
                                    'Use ${timeFmt.format(liveConflict.suggestedStart)}',
                                    style: AppFonts.poppins(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Manually override conflict',
                                  style: AppFonts.poppins(
                                    color: colors.text,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Switch(
                                  value: _allowOverride,
                                  activeTrackColor: AppColors.primaryRed,
                                  onChanged: (v) => setState(() => _allowOverride = v),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ] else ...[
                    // Flexible Todo Fields: Priority, Preferred Window, Due Date, Estimated Minutes
                    _sectionLabel('Priority', colors),
                    const SizedBox(height: 6),
                    _horizontalChips(
                      items: _priorities,
                      selectedCode: _priority,
                      colors: colors,
                      onSelect: (code) => setState(() => _priority = code),
                    ),
                    const SizedBox(height: 14),

                    _sectionLabel('Preferred Window', colors),
                    const SizedBox(height: 6),
                    _horizontalChips(
                      items: _windows,
                      selectedCode: _preferredWindow,
                      colors: colors,
                      onSelect: (code) => setState(() => _preferredWindow = code),
                    ),
                    const SizedBox(height: 14),

                    _sectionLabel('Due Date (optional)', colors),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: _pickDueDate,
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: colors.panel,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: colors.border),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.flag_outlined,
                                    color: AppColors.primaryRed,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _dueDate != null
                                          ? DateFormat('EEE, d MMM yyyy').format(_dueDate!)
                                          : 'No deadline set',
                                      style: AppFonts.poppins(
                                        color: _dueDate != null ? colors.text : colors.muted,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'Pick',
                                    style: AppFonts.poppins(
                                      color: AppColors.primaryRed,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (_dueDate != null) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Clear due date',
                            icon: Icon(Icons.close_rounded, color: colors.muted),
                            onPressed: () => setState(() => _dueDate = null),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),

                    _sectionLabel('Estimated Effort', colors),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [15, 30, 45, 60, 90, 120].map((mins) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _choiceChip(
                              label: '${mins}m',
                              selected: _estimatedMinutes == mins,
                              colors: colors,
                              onTap: () => setState(() => _estimatedMinutes = mins),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Sticky Footer Buttons
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
              decoration: BoxDecoration(
                color: colors.card,
                border: Border(top: BorderSide(color: colors.border.withValues(alpha: 0.7))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.muted,
                        side: BorderSide(color: colors.border),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                      child: Text(
                        'Cancel',
                        style: AppFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryRed,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: colors.muted.withValues(alpha: 0.25),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: canSave ? () => _submit(liveConflict) : null,
                      child: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              (liveConflict != null && _allowOverride)
                                  ? 'Override & Save'
                                  : (isEdit ? 'Save Changes' : 'Save Item'),
                              style: AppFonts.poppins(fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text, AppColors colors) {
    return Text(
      text,
      style: AppFonts.poppins(
        color: colors.muted,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _styledTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required AppColors colors,
    int maxLines = 1,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      onChanged: onChanged,
      style: AppFonts.poppins(color: colors.text, fontSize: 13.5),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: AppFonts.poppins(color: colors.muted, fontSize: 13),
        hintStyle: AppFonts.poppins(color: colors.muted.withValues(alpha: 0.7), fontSize: 12.5),
        filled: true,
        fillColor: colors.panel,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primaryRed, width: 1.6),
        ),
      ),
    );
  }

  Widget _horizontalChips({
    required List<({String code, String label})> items,
    required String selectedCode,
    required AppColors colors,
    required ValueChanged<String> onSelect,
  }) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: items.map((item) {
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _choiceChip(
              label: item.label,
              selected: selectedCode == item.code,
              colors: colors,
              onTap: () => onSelect(item.code),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _choiceChip({
    required String label,
    required bool selected,
    required AppColors colors,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? AppColors.primaryRed : colors.panel,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.primaryRed : colors.border,
            ),
          ),
          child: Text(
            label,
            style: AppFonts.poppins(
              color: selected ? Colors.white : colors.text,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _ToggleTrackTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final AppColors colors;
  final VoidCallback onTap;

  const _ToggleTrackTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primaryRed : colors.panel,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.primaryRed : colors.border,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: selected ? Colors.white : colors.muted),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppFonts.poppins(
                  color: selected ? Colors.white : colors.text,
                  fontSize: 12.5,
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

class _ContactPickItem {
  final int? contactId;
  final int? cardId;
  final String name;
  final String phone;
  final String subtitle;
  final bool isSmartCard;

  const _ContactPickItem({
    this.contactId,
    this.cardId,
    required this.name,
    required this.phone,
    required this.subtitle,
    required this.isSmartCard,
  });
}

class _SmartCardContactPickerSheet extends StatefulWidget {
  final List<_ContactPickItem> candidates;
  final AppColors colors;

  const _SmartCardContactPickerSheet({
    required this.candidates,
    required this.colors,
  });

  @override
  State<_SmartCardContactPickerSheet> createState() => _SmartCardContactPickerSheetState();
}

class _SmartCardContactPickerSheetState extends State<_SmartCardContactPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.candidates.take(60).toList()
        : widget.candidates
            .where((c) =>
                c.name.toLowerCase().contains(q) ||
                c.phone.toLowerCase().contains(q) ||
                c.subtitle.toLowerCase().contains(q))
            .take(60)
            .toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Link SmartCard Contact',
                    style: AppFonts.poppins(
                      color: colors.text,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: colors.muted),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              style: AppFonts.poppins(color: colors.text, fontSize: 13.5),
              decoration: InputDecoration(
                hintText: 'Search contacts by name, phone, or company...',
                hintStyle: AppFonts.poppins(color: colors.muted, fontSize: 12.5),
                prefixIcon: Icon(Icons.search_rounded, color: colors.muted, size: 19),
                filled: true,
                fillColor: colors.panel,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: colors.border),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No matching contacts found.',
                      style: AppFonts.poppins(color: colors.muted, fontSize: 13),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => Divider(height: 1, color: colors.border.withValues(alpha: 0.4)),
                    itemBuilder: (_, idx) {
                      final item = filtered[idx];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: item.isSmartCard
                              ? AppColors.primaryRed.withValues(alpha: 0.14)
                              : colors.panel,
                          child: Text(
                            item.name.isNotEmpty ? item.name[0].toUpperCase() : '?',
                            style: AppFonts.poppins(
                              color: item.isSmartCard ? AppColors.primaryRed : colors.text,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.poppins(
                                  color: colors.text,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (item.isSmartCard) ...[
                              const SizedBox(width: 5),
                              const Icon(
                                Icons.verified_rounded,
                                size: 15,
                                color: AppColors.primaryRed,
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          item.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.poppins(color: colors.muted, fontSize: 12),
                        ),
                        onTap: () => Navigator.of(context).pop(item),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
