import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ui/app_button.dart';
import '../../core/ui/radar_chart.dart';

/// 认知评估骨架（对应原版 UIUserEval：选年龄段 → 逐题 P/E/F → 六维雷达图）。
///
/// 原版流程：toggleLevel1~6 选年龄段 → 逐题家长按 P/E/F 三级提示勾选
/// （P=口头提示 E=手势 F=示范【推断】）→ 完成 → 雷达图 + 返回修改。
/// 结果原版不保存；题库未定——脚手架用示例题撑流程，题型契约
/// （P/E/F 三级 → 六维 0~1 值串）已固化为 RadarChart 输入。
class EvalScreen extends ConsumerStatefulWidget {
  const EvalScreen({super.key});

  @override
  ConsumerState<EvalScreen> createState() => _EvalScreenState();
}

class _EvalScreenState extends ConsumerState<EvalScreen> {
  static const List<String> _ageBands = [
    '1岁（0~12月）',
    '2岁（13~24月）',
    '3岁（25~36月）',
    '4岁（37~48月）',
    '5岁（49~60月）',
    '6岁（61~72月）',
  ];

  static const List<String> _dimensionLabels = [
    '数与量',
    '语言理解',
    '语义认知',
    '社交沟通',
    '常识认知',
    '精细动作',
  ];

  int? _ageBandIndex;
  int _questionIndex = 0;
  final Map<int, int> _answers = {}; // 题序 → P/E/F（0/1/2）

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('认知评估')),
      body: _ageBandIndex == null ? _buildAgePick() : _buildQuestions(),
    );
  }

  Widget _buildAgePick() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('请选择孩子年龄段',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (var i = 0; i < _ageBands.length; i++)
                OutlinedButton(
                  onPressed: () => setState(() => _ageBandIndex = i),
                  child: Text(_ageBands[i]),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuestions() {
    final questions = sampleEvalQuestions;
    if (_questionIndex >= questions.length) {
      return _buildResult();
    }
    final q = questions[_questionIndex];
    final selected = _answers[_questionIndex];

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('第 ${_questionIndex + 1}/${questions.length} 题',
              style: const TextStyle(color: Color(0xFF757575))),
          const SizedBox(height: 8),
          Text(q.stem,
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('家长指导：${q.guidance}',
              style: const TextStyle(fontSize: 14, color: Color(0xFF757575))),
          const SizedBox(height: 24),
          Wrap(
            spacing: 12,
            children: [
              for (var i = 0; i < q.options.length; i++)
                ChoiceChip(
                  label: Text(q.options[i]),
                  selected: selected == i,
                  onSelected: (_) => setState(() {
                    _answers[_questionIndex] = i;
                  }),
                ),
            ],
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              OutlinedButton(
                onPressed: _questionIndex > 0
                    ? () => setState(() => _questionIndex--)
                    : null,
                child: const Text('上一题'),
              ),
              AppButton(
                onPressed: selected == null
                    ? null
                    : () => setState(() => _questionIndex++),
                child: Text(_questionIndex == questions.length - 1
                    ? '完成评估'
                    : '下一题'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResult() {
    // P/E/F → 0~1 值映射（原版映射表未还原，此为可调脚手架实现：
    // P 无提示=满分 1.0，E 手势=0.6，F 示范=0.3）。
    const scoreByLevel = [1.0, 0.6, 0.3];
    final questions = sampleEvalQuestions;
    // 示例题按维度均分到六维（题库定稿后按题目 dimension 字段聚合）。
    final perDim = questions.length ~/ 6;
    final values = <double>[];
    for (var d = 0; d < 6; d++) {
      var sum = 0.0;
      var count = 0;
      for (var i = d * perDim; i < (d + 1) * perDim && i < questions.length; i++) {
        final level = _answers[i];
        if (level != null) {
          sum += scoreByLevel[level];
          count++;
        }
      }
      values.add(count == 0 ? 0.0 : sum / count);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          RadarChart(
            dimensionLabels: _dimensionLabels,
            series: [RadarSeries(name: '本次评估', values: values)],
          ),
          const SizedBox(height: 24),
          Text(
            '${_ageBands[_ageBandIndex!]} · 六维能力雷达图',
            style: const TextStyle(fontSize: 16, color: Color(0xFF616161)),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton(
                onPressed: () => setState(() {
                  _questionIndex = 0;
                  _answers.clear();
                }),
                child: const Text('返回修改'),
              ),
              const SizedBox(width: 16),
              AppButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('完成'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 示例评估题（题库未定，仅撑流程）。
class EvalQuestion {
  const EvalQuestion({
    required this.stem,
    required this.guidance,
    required this.options,
  });

  final String stem;
  final String guidance;
  final List<String> options;
}

const List<EvalQuestion> sampleEvalQuestions = [
  EvalQuestion(
    stem: '将杯子、勺子、袜子、鞋子的图片或实物摆好，让小朋友按指令取物，如：给我一个杯子',
    guidance: 'P_无提示，能至少拿出3件物件',
    options: ['P_无提示完成', 'E_手势提示完成', 'F_示范后完成'],
  ),
  EvalQuestion(
    stem: '指认常见物品名称：苹果、香蕉、汽车（各 2 张图中指认）',
    guidance: 'P_无提示正确指认',
    options: ['P_无提示完成', 'E_手势提示完成', 'F_示范后完成'],
  ),
  EvalQuestion(
    stem: '模仿两步动作：拍手 → 拍腿',
    guidance: 'P_无提示连续完成两步',
    options: ['P_无提示完成', 'E_手势提示完成', 'F_示范后完成'],
  ),
  EvalQuestion(
    stem: '用手指点数 1~5 个物件并说出总数',
    guidance: 'P_无提示点数并说出总数',
    options: ['P_无提示完成', 'E_手势提示完成', 'F_示范后完成'],
  ),
  EvalQuestion(
    stem: '见人会主动打招呼（挥手/说你好）',
    guidance: 'P_在自然情境下主动发生',
    options: ['P_无提示完成', 'E_手势提示完成', 'F_示范后完成'],
  ),
  EvalQuestion(
    stem: '用拇指食指捏起小珠子放入瓶中（10 粒）',
    guidance: 'P_无提示完成 8 粒以上',
    options: ['P_无提示完成', 'E_手势提示完成', 'F_示范后完成'],
  ),
];
