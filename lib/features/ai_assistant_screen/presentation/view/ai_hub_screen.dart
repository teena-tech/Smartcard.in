import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/widgets/master_app_bar.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_assistant_sheet.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_history_tab.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_schedule_tab.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_settings_screen.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/viewmodel/ai_assistant_viewmodel.dart';
import 'package:smartcard_flutter/features/customize_theme_screen/presentation/viewmodel/theme_viewmodel.dart';

/// SmartCard Executive AI Hub Shell:
/// Uses SmartCard's [MasterAppBar], theme-aware gradient canvas (`light` / `dark` / `black`),
/// 3 cohesive tabs (Schedule | History | Settings), and SmartCard Red Voice Mic FAB.
class AiHubScreen extends ConsumerStatefulWidget {
  final int initialTabIndex;

  const AiHubScreen({
    super.key,
    this.initialTabIndex = 0,
  });

  @override
  ConsumerState<AiHubScreen> createState() => _AiHubScreenState();
}

class _AiHubScreenState extends ConsumerState<AiHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );
    Future.microtask(() => ref.read(aiAssistantViewModelProvider.notifier).bootstrap());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _openVoiceAssistant() {
    AiAssistantSheet.show(context);
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(themeViewModelProvider);
    final colors = themeState.colors;
    final vm = ref.read(aiAssistantViewModelProvider.notifier);

    return Scaffold(
      backgroundColor: colors.backgroundStart,
      appBar: MasterAppBar(
        titleText: 'SmartCard AI Hub',
        showBackButton: true,
        showProfile: true,
        extraActions: [
          IconButton(
            tooltip: 'Refresh Schedule & History',
            icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 22),
            onPressed: () {
              vm.loadTasks();
              vm.loadHistory();
            },
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [colors.backgroundStart, colors.backgroundEnd],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Column(
          children: [
            // SmartCard Segmented 3-Tab Switcher
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: colors.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.border),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicator: BoxDecoration(
                    color: AppColors.primaryRed,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  labelColor: Colors.white,
                  unselectedLabelColor: colors.muted,
                  labelStyle: AppFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                  unselectedLabelStyle: AppFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                  tabs: const [
                    Tab(
                      height: 38,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.calendar_today_rounded, size: 15),
                          SizedBox(width: 5),
                          Text('Schedule'),
                        ],
                      ),
                    ),
                    Tab(
                      height: 38,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.history_rounded, size: 16),
                          SizedBox(width: 5),
                          Text('History'),
                        ],
                      ),
                    ),
                    Tab(
                      height: 38,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.tune_rounded, size: 15),
                          SizedBox(width: 5),
                          Text('Settings'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Active Tab View
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  AiScheduleTab(onOpenVoiceSheet: _openVoiceAssistant),
                  const AiHistoryTab(),
                  const AiSettingsBody(),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'ai_hub_voice_fab',
        backgroundColor: AppColors.primaryRed,
        foregroundColor: Colors.white,
        elevation: 6,
        onPressed: _openVoiceAssistant,
        icon: const Icon(Icons.mic_rounded, size: 22),
        label: Text(
          'Ask AI',
          style: AppFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
    );
  }
}
