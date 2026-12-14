import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai4asd/content/models/word.dart';
import 'package:ai4asd/core/progress/progress_models.dart';
import 'package:ai4asd/core/record/mastery_evaluator.dart';
import 'package:ai4asd/features/progress/word_list_tab.dart';

List<WordProgress> _words() => [
      const WordProgress(
        word: Word(wordId: 'food_0', name: '饼干', categoryId: 'food'),
        categoryName: '食物',
        status: WordStatus.mastered,
        stuck: false,
        disabled: false,
      ),
      const WordProgress(
        word: Word(wordId: 'food_1', name: '杯子', categoryId: 'food'),
        categoryName: '食物',
        status: WordStatus.learning,
        stuck: true,
        disabled: false,
      ),
      const WordProgress(
        word: Word(wordId: 'food_2', name: '酸奶', categoryId: 'food'),
        categoryName: '食物',
        status: WordStatus.learning,
        stuck: false,
        disabled: true,
      ),
    ];

void main() {
  testWidgets('词表显示状态、卡住与停用', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: WordListTab(words: _words()))),
    );
    expect(find.text('食物'), findsOneWidget);
    expect(find.text('饼干'), findsOneWidget);
    expect(find.text('卡住'), findsOneWidget);
    expect(find.text('已停用'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, '已掌握'), findsOneWidget);
  });

  testWidgets('筛选只看学习中', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: WordListTab(words: _words()))),
    );
    await tester.tap(find.widgetWithText(FilterChip, '学习中'));
    await tester.pumpAndSettle();
    expect(find.text('饼干'), findsNothing);
    expect(find.text('杯子'), findsOneWidget);
  });
}
