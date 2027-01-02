import 'package:flutter/material.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_hub_screen.dart';

/// Backwards-compatible entry point forwarding directly to the new SmartCard [AiHubScreen].
class AiTasksDashboardScreen extends StatelessWidget {
  final int initialTabIndex;

  const AiTasksDashboardScreen({
    super.key,
    this.initialTabIndex = 0,
  });

  @override
  Widget build(BuildContext context) {
    return AiHubScreen(initialTabIndex: initialTabIndex);
  }
}
