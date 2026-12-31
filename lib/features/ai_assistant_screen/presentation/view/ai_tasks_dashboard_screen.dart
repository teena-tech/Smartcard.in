import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_settings_screen.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/viewmodel/ai_assistant_viewmodel.dart';

class AiTasksDashboardScreen extends ConsumerStatefulWidget {
  const AiTasksDashboardScreen({super.key});

  @override
  ConsumerState<AiTasksDashboardScreen> createState() => _AiTasksDashboardScreenState();
}

class _AiTasksDashboardScreenState extends ConsumerState<AiTasksDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    Future.microtask(() => ref.read(aiAssistantViewModelProvider.notifier).loadTasks());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiAssistantViewModelProvider);
    final vm = ref.read(aiAssistantViewModelProvider.notifier);

    final pendingEvents = state.tasks
        .where((t) => t.status != 'COMPLETED' && t.type == 'FIXED_EVENT')
        .toList();
    final pendingTodos = state.tasks
        .where((t) => t.status != 'COMPLETED' && t.type != 'FIXED_EVENT')
        .toList();
    final completed = state.tasks.where((t) => t.status == 'COMPLETED').toList();

    return Scaffold(
      backgroundColor: const Color(0xFFFDF8F8),
      appBar: AppBar(
        backgroundColor: AppColors.primaryRed,
        foregroundColor: Colors.white,
        title: const Text('AI Schedule & Tasks'),
        actions: [
          IconButton(
            tooltip: 'Play Daily Briefing',
            icon: const Icon(Icons.record_voice_over),
            onPressed: () => vm.playDailyBriefing(),
          ),
          IconButton(
            tooltip: 'AI Settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AiSettingsScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => vm.loadTasks(),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            Tab(text: 'Events (${pendingEvents.length})'),
            Tab(text: 'To-Dos (${pendingTodos.length})'),
            Tab(text: 'Done (${completed.length})'),
          ],
        ),
      ),
      body: state.isLoadingTasks && state.tasks.isEmpty
          ? const Center(child: CircularProgressIndicator(color: AppColors.primaryRed))
          : TabBarView(
              controller: _tabController,
              children: [
                _TaskListTab(tasks: pendingEvents, emptyText: 'No upcoming appointments yet.'),
                _TaskListTab(tasks: pendingTodos, emptyText: 'No pending tasks or reminders.'),
                _TaskListTab(tasks: completed, emptyText: 'No completed items yet.'),
              ],
            ),
    );
  }
}

class _TaskListTab extends ConsumerWidget {
  final List<AiTaskModel> tasks;
  final String emptyText;

  const _TaskListTab({required this.tasks, required this.emptyText});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vm = ref.read(aiAssistantViewModelProvider.notifier);

    if (tasks.isEmpty) {
      return Center(
        child: Text(emptyText, style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: tasks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final task = tasks[index];
        final dt = task.startDatetime ?? task.dueDatetime;
        final timeLabel = dt != null ? DateFormat('EEE, dd MMM • hh:mm a').format(dt) : 'Flexible';

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Checkbox(
                    value: task.status == 'COMPLETED',
                    activeColor: AppColors.primaryRed,
                    onChanged: (_) => vm.toggleTaskCompleted(task),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          task.title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            decoration: task.status == 'COMPLETED' ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$timeLabel • ${task.category} • ${task.priority}',
                          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.delete_outline, color: Colors.grey.shade500, size: 20),
                    onPressed: () => vm.deleteTask(task),
                  ),
                ],
              ),
              if ((task.linkedContactPhone ?? '').trim().isNotEmpty) ...[
                const Divider(height: 12),
                Row(
                  children: [
                    Icon(Icons.person_outline, size: 15, color: Colors.grey.shade700),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        task.linkedContactName ?? task.linkedContactPhone!,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.call, size: 15),
                      label: const Text('Call', style: TextStyle(fontSize: 12)),
                      onPressed: () => launchUrl(Uri(scheme: 'tel', path: task.linkedContactPhone!.trim())),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.chat, size: 15),
                      label: const Text('WhatsApp', style: TextStyle(fontSize: 12)),
                      onPressed: () {
                        final digits = task.linkedContactPhone!.replaceAll(RegExp(r'\D'), '');
                        launchUrl(Uri.parse('https://wa.me/$digits'), mode: LaunchMode.externalApplication);
                      },
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
