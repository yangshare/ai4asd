import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'today_state.dart';

/// 今日完成页（规格 §5.4）：到点即止，不提供「再来一轮」。
class TodayCompleteView extends StatelessWidget {
  const TodayCompleteView({super.key, required this.today});

  final TodayState today;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.emoji_events, size: 90, color: Color(0xFFFFC107)),
          const SizedBox(height: 16),
          const Text(
            '今天完成啦！',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            '今天练了 ${today.sayWordCount} 个词，主动说出 ${today.spontaneousCount} 次。',
            style: const TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 8),
          const Text(
            '明天见。',
            style: TextStyle(fontSize: 18, color: Color(0xFF8D6E63)),
          ),
          const SizedBox(height: 24),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => context.push('/library'),
                child: const Text('去课程库看看'),
              ),
              OutlinedButton(
                onPressed: () => context.push('/progress'),
                child: const Text('看进步'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
