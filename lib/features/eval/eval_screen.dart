import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clock.dart';
import '../../core/eval/eval_models.dart';
import '../../core/eval/eval_store.dart';
import '../../core/plan/day_utils.dart';
import '../../core/speech/prompt_level.dart';
import '../../core/storage/prefs_service.dart';
import '../../core/storage/storage_keys.dart';
import '../../core/ui/app_button.dart';
import '../../core/ui/radar_chart.dart';
import '../progress/progress_controller.dart';
import '../today/today_hints.dart';
import 'eval_questions.dart';

/// 评估流程阶段：读历史 → 选年龄段（含历史对比）→ 逐题作答 → 结果。
enum _EvalPhase { loading, error, agePick, questions, result }

/// 认知评估页（规格 §5）。
///
/// 流程：加载历史 → 无历史选年龄段后开始，有历史先展示首次/本次对比 →
/// 24 题逐题 P/E/F → 六维雷达 + 建议档位 → 保存并完成。
///
/// 建议档位只作展示，绝不写入 `settings.tier`；只有「保存并完成」落盘。
class EvalScreen extends ConsumerStatefulWidget {
  const EvalScreen({super.key});

  @override
  ConsumerState<EvalScreen> createState() => _EvalScreenState();
}

class _EvalScreenState extends ConsumerState<EvalScreen> {
  static const Color _firstColor = Color(0xFF63B8FF);
  static const Color _currentColor = Color(0xFFFFB74D);

  static final List<String> _dimensionLabels = EvalDimension.values
      .map((d) => d.label)
      .toList(growable: false);

  _EvalPhase _phase = _EvalPhase.loading;
  List<EvalResult> _history = const [];
  String? _selectedAgeBand;
  int _questionIndex = 0;
  final Map<String, PromptLevel> _answers = {}; // qid → P/E/F
  bool _saving = false;
  String _loadError = '';

  /// 「重新评估」后收起历史对比，回到年龄段选择（规格 §6.3）。
  bool _hideHistory = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final history = await ref.read(evalStoreProvider).loadAll();
      if (!mounted) return;
      final savedBand = ref
          .read(sharedPrefsProvider)
          .getString(StorageKeys.profileAgeBand);
      setState(() {
        _history = history;
        _selectedAgeBand = evalAgeBands.contains(savedBand) ? savedBand : null;
        _phase = _EvalPhase.agePick;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = '$e';
        _phase = _EvalPhase.error;
      });
    }
  }

  /// 读取失败：给出错误与重试，避免永久停在 loading。
  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('评估历史加载失败：$_loadError'),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () {
              setState(() => _phase = _EvalPhase.loading);
              _load();
            },
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('认知评估')),
      body: switch (_phase) {
        _EvalPhase.loading => const Center(child: CircularProgressIndicator()),
        _EvalPhase.error => _buildError(),
        _EvalPhase.agePick => _buildAgePick(),
        _EvalPhase.questions => _buildQuestions(),
        _EvalPhase.result => _buildResult(),
      },
    );
  }

  // ---- 年龄段 / 历史对比 ----

  Widget _buildAgePick() {
    final today = dayString(ref.read(nowProvider)());
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_history.isNotEmpty && !_hideHistory) ...[
          _buildHistorySection(today),
          const Divider(height: 32),
        ],
        const Text(
          '请选择孩子年龄段',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final band in evalAgeBands)
              OutlinedButton(
                onPressed: () => setState(() => _selectedAgeBand = band),
                style: OutlinedButton.styleFrom(
                  backgroundColor: _selectedAgeBand == band
                      ? const Color(0x2263B8FF)
                      : null,
                ),
                child: Text(band),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Center(
          child: AppButton(
            // 点击时再读当前选择：年龄段按钮与「开始评估」常在同一帧内被
            // 连续点击，若按 build 时的选择禁用会吞掉这次点击。
            onPressed: _onStartPressed,
            child: const Text('开始评估'),
          ),
        ),
      ],
    );
  }

  /// 历史对比区：到期提醒 + 日期 + 雷达 + 图例 + 重新评估。
  ///
  /// 只有 1 条历史时无法对比，展示单系列并提示 4 周后再来。
  Widget _buildHistorySection(String today) {
    final canCompare = _history.length >= 2;
    final first = _history.first;
    // 「本次」与复评到期同口径：取 day <= today 的最近一次有效评估。
    final latest =
        latestEvalOnOrBefore(today: today, history: _history) ?? _history.last;
    final due = isEvalDue(today: today, history: _history);
    final days = daysSinceLatestEval(today: today, history: _history);
    final series = canCompare
        ? [
            RadarSeries(name: '首次评估', values: first.values, color: _firstColor),
            RadarSeries(
              name: '本次评估',
              values: latest.values,
              color: _currentColor,
            ),
          ]
        : [
            RadarSeries(
              name: '本次评估',
              values: latest.values,
              color: _currentColor,
            ),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (due)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '距上次评估已 ${days ?? 0} 天，建议复评',
              style: const TextStyle(color: Color(0xFFE65100)),
            ),
          ),
        if (canCompare)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '首次 ${first.day}',
                style: const TextStyle(color: Color(0xFF616161)),
              ),
              const SizedBox(width: 24),
              Text(
                '本次 ${latest.day}',
                style: const TextStyle(color: Color(0xFF616161)),
              ),
            ],
          )
        else
          Center(
            child: Text(
              '本次 ${latest.day}',
              style: const TextStyle(color: Color(0xFF616161)),
            ),
          ),
        const SizedBox(height: 12),
        Center(
          child: RadarChart(dimensionLabels: _dimensionLabels, series: series),
        ),
        const SizedBox(height: 8),
        _buildLegend(showFirst: canCompare),
        if (!canCompare) ...[
          const SizedBox(height: 8),
          const Center(
            child: Text(
              '4 周后再来看对比',
              style: TextStyle(color: Color(0xFF757575)),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Center(
          child: AppButton(
            onPressed: _startReassessment,
            child: const Text('重新评估'),
          ),
        ),
      ],
    );
  }

  Widget _buildLegend({required bool showFirst}) {
    Widget dot(Color color) => Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (showFirst) ...[
          dot(_firstColor),
          const SizedBox(width: 6),
          const Text('首次评估', style: TextStyle(fontSize: 13)),
          const SizedBox(width: 20),
        ],
        dot(_currentColor),
        const SizedBox(width: 6),
        const Text('本次评估', style: TextStyle(fontSize: 13)),
      ],
    );
  }

  // ---- 作答 ----

  void _onStartPressed() {
    if (_selectedAgeBand == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先选择年龄段')));
      return;
    }
    _startAssessment();
  }

  void _startAssessment() {
    setState(() {
      _answers.clear();
      _questionIndex = 0;
      _phase = _EvalPhase.questions;
    });
  }

  /// 重新评估：按规格 §6.3 先回到年龄段选择，并预选上次评估的年龄段。
  void _startReassessment() {
    final today = dayString(ref.read(nowProvider)());
    final latest = latestEvalOnOrBefore(today: today, history: _history);
    final latestBand = latest?.ageBand ?? '';
    setState(() {
      _hideHistory = true;
      if (evalAgeBands.contains(latestBand)) {
        _selectedAgeBand = latestBand;
      }
      _answers.clear();
      _questionIndex = 0;
      _phase = _EvalPhase.agePick;
    });
  }

  Widget _buildQuestions() {
    final question = evalQuestions[_questionIndex];
    final selected = _answers[question.id];
    final isLast = _questionIndex == evalQuestions.length - 1;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            Text(
              question.dimension.label,
              style: const TextStyle(
                color: Color(0xFF63B8FF),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '第 ${_questionIndex + 1}/${evalQuestions.length} 题',
              style: const TextStyle(color: Color(0xFF757575)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          question.stem,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          '家长指导：${question.guidance}',
          style: const TextStyle(fontSize: 14, color: Color(0xFF757575)),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            for (var i = 0; i < evalOptionLabels.length; i++)
              ChoiceChip(
                label: Text(evalOptionLabels[i]),
                selected: selected == PromptLevel.values[i],
                onSelected: (_) => setState(() {
                  _answers[question.id] = PromptLevel.values[i];
                }),
              ),
          ],
        ),
        const SizedBox(height: 40),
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
              // key 防止结果页按钮复用本题导航按钮的防抖状态。
              key: const ValueKey('eval_next'),
              // 连续 24 题作答，导航按钮不做 600ms 防抖。
              debounceMs: 0,
              onPressed: selected == null
                  ? null
                  : () {
                      setState(() {
                        if (isLast) {
                          _phase = _EvalPhase.result;
                        } else {
                          _questionIndex++;
                        }
                      });
                    },
              child: Text(isLast ? '完成评估' : '下一题'),
            ),
          ],
        ),
      ],
    );
  }

  // ---- 结果 ----

  Widget _buildResult() {
    final values = evalDimensionValues(_answers);
    final hasHistory = _history.isNotEmpty;
    final series = [
      if (hasHistory)
        RadarSeries(
          name: '首次评估',
          values: _history.first.values,
          color: _firstColor,
        ),
      RadarSeries(name: '本次评估', values: values, color: _currentColor),
    ];
    final tier = suggestTier(values);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: RadarChart(dimensionLabels: _dimensionLabels, series: series),
        ),
        const SizedBox(height: 12),
        _buildLegend(showFirst: hasHistory),
        const SizedBox(height: 12),
        Center(
          child: Text(
            '${_selectedAgeBand ?? ''} · 六维能力雷达图',
            style: const TextStyle(fontSize: 16, color: Color(0xFF616161)),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            '建议档位 $tier（当前词库仅含档位 2，建议仅供参考）',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton(
              onPressed: () => setState(() {
                _questionIndex = 0;
                _phase = _EvalPhase.questions;
              }),
              child: const Text('返回修改'),
            ),
            const SizedBox(width: 16),
            AppButton(
              key: const ValueKey('eval_save'),
              onPressed: _saving ? null : _save,
              child: const Text('保存并完成'),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final now = ref.read(nowProvider)();
    final result = EvalResult(
      ts: now.toIso8601String(),
      day: dayString(now),
      ageBand: _selectedAgeBand ?? '',
      values: evalDimensionValues(_answers),
      answers: Map<String, PromptLevel>.of(_answers),
    );
    var saved = false;
    try {
      await ref.read(evalStoreProvider).append(result);
      saved = true;
    } catch (_) {
      // 落盘失败：留在结果页，允许重试（评估历史是唯一持久化路径，
      // 静默失败会让家长误以为已保存）。
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('保存失败，请重试')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (saved && mounted) {
      // 评估历史已变：今日页复评提示与进步页数据都要按新历史重算。
      // 因此从补练/今日页进入并保存后，回到今日页的复评横幅也会清除。
      // 只在成功分支触发：失败时保持原样，允许重试；卸载后不碰 ref。
      ref.invalidate(todayHintsProvider);
      ref.invalidate(progressProvider);
      Navigator.of(context).maybePop();
    }
  }
}
