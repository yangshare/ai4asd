import '../../core/eval/eval_models.dart';
import '../../core/speech/prompt_level.dart';

/// 年龄段六档文案：与 EvalScreen / ProfileScreen 保持一致。
///
/// 年龄段只作为评估结果元数据保存与展示，不参与选题（全年龄共用一套题，
/// 保证复评分数严格可比，规格 §5.1）。
const List<String> evalAgeBands = [
  '1岁（0~12月）',
  '2岁（13~24月）',
  '3岁（25~36月）',
  '4岁（37~48月）',
  '5岁（49~60月）',
  '6岁（61~72月）',
];

/// 每题统一的 P/E/F 选项文案（规格附录 A）。
const List<String> evalOptionLabels = [
  'P_无提示完成',
  'E_提示后完成',
  'F_示范后完成或未完成',
];

/// 24 题题库，严格照规格附录 A 逐条录入。
///
/// 顺序按维度分组（数量→语言→语义→社交→常识→精细），与 [EvalDimension]
/// 枚举顺序一致；`const` 列表维护，不引入资源加载。
const List<EvalQuestion> evalQuestions = [
  // 数与量
  EvalQuestion(
    id: 'q_num_1',
    dimension: EvalDimension.quantity,
    stem: '在桌上放 5 块积木，对孩子说「给我 3 块积木」。',
    guidance: '无提示拿对 3 块。',
  ),
  EvalQuestion(
    id: 'q_num_2',
    dimension: EvalDimension.quantity,
    stem: '把 5 块积木排成一排，让孩子一边用手指点一边数，最后说出总数。',
    guidance: '手口一致点数并说对总数。',
  ),
  EvalQuestion(
    id: 'q_num_3',
    dimension: EvalDimension.quantity,
    stem: '左右两堆放积木（3 块 vs 5 块），问孩子「哪边多？」。',
    guidance: '无提示指对多的一边。',
  ),
  EvalQuestion(
    id: 'q_num_4',
    dimension: EvalDimension.quantity,
    stem: '出示数字卡 1、3、5、7、9，让孩子说出数字。',
    guidance: '无提示说对 3 个以上。',
  ),

  // 语言理解
  EvalQuestion(
    id: 'q_lang_1',
    dimension: EvalDimension.language,
    stem: '准备杯子、球、勺子，对孩子说「把杯子给我」「把球放桌上」「拿勺子」中的 3 条指令。',
    guidance: '无提示完成至少 2 条。',
  ),
  EvalQuestion(
    id: 'q_lang_2',
    dimension: EvalDimension.language,
    stem: '对孩子说「先拿苹果，再放到桌上」（连续两步指令）。',
    guidance: '无提示按顺序完成两步。',
  ),
  EvalQuestion(
    id: 'q_lang_3',
    dimension: EvalDimension.language,
    stem: '摆出苹果、香蕉、汽车、杯子 4 张图卡，逐一问「这是哪个？」。',
    guidance: '无提示说对 3 个以上。',
  ),
  EvalQuestion(
    id: 'q_lang_4',
    dimension: EvalDimension.language,
    stem: '把球放在桌子上面，再放到桌子下面，对孩子说「把球放到桌子下面」。',
    guidance: '无提示放对。',
  ),

  // 语义认知
  EvalQuestion(
    id: 'q_sem_1',
    dimension: EvalDimension.semantic,
    stem: '准备杯子、梳子、勺子，问「哪个用来喝水？」「哪个用来梳头？」「哪个用来吃饭？」。',
    guidance: '无提示配对至少 2 组。',
  ),
  EvalQuestion(
    id: 'q_sem_2',
    dimension: EvalDimension.semantic,
    stem: '混放 3 张水果图卡和 3 张动物图卡，让孩子把水果和动物分开。',
    guidance: '无提示全部分对。',
  ),
  EvalQuestion(
    id: 'q_sem_3',
    dimension: EvalDimension.semantic,
    stem: '出示 3 张图卡（2 张同类 + 1 张不同类），问「哪一张不一样？」。',
    guidance: '无提示指对。',
  ),
  EvalQuestion(
    id: 'q_sem_4',
    dimension: EvalDimension.semantic,
    stem: '准备一大一小两个球、一长一短两根棒，依次问「哪个大？」「哪个小？」「哪个长？」「哪个短？」。',
    guidance: '无提示答对至少 3 问。',
  ),

  // 社交沟通
  EvalQuestion(
    id: 'q_soc_1',
    dimension: EvalDimension.social,
    stem: '在孩子背后 1 米处叫他的名字 3 次（每次间隔 5 秒）。',
    guidance: '3 次中至少 2 次转头或看过来。',
  ),
  EvalQuestion(
    id: 'q_soc_2',
    dimension: EvalDimension.social,
    stem: '家人回家时，观察孩子是否会挥手或说「你好」。',
    guidance: '自然情境下主动做。',
  ),
  EvalQuestion(
    id: 'q_soc_3',
    dimension: EvalDimension.social,
    stem: '和孩子玩滚球，你一次、他一次，观察能否轮流 3 个来回。',
    guidance: '无提示完成 3 个来回。',
  ),
  EvalQuestion(
    id: 'q_soc_4',
    dimension: EvalDimension.social,
    stem: '把喜欢的零食放在看得见但拿不到的地方，观察孩子是否用手指指。',
    guidance: '主动用手指指。',
  ),

  // 常识认知
  EvalQuestion(
    id: 'q_gk_1',
    dimension: EvalDimension.general,
    stem: '出示红、黄、蓝 3 张色卡，问「哪个是红色？」「哪个是黄色？」「哪个是蓝色？」。',
    guidance: '无提示答对 3 个。',
  ),
  EvalQuestion(
    id: 'q_gk_2',
    dimension: EvalDimension.general,
    stem: '出示圆形、方形、三角形积木或图卡，问「哪个是圆形？」「哪个是方形？」「哪个是三角形？」。',
    guidance: '无提示答对 3 个。',
  ),
  EvalQuestion(
    id: 'q_gk_3',
    dimension: EvalDimension.general,
    stem: '出示猫、狗、牛图卡，问「猫怎么叫？」「狗怎么叫？」「牛怎么叫？」。',
    guidance: '无提示答对至少 2 个。',
  ),
  EvalQuestion(
    id: 'q_gk_4',
    dimension: EvalDimension.general,
    stem: '出示雨伞、牙刷、勺子图卡，问「哪个用来挡雨？」「哪个用来刷牙？」「哪个用来吃饭？」。',
    guidance: '无提示答对至少 2 个。',
  ),

  // 精细动作
  EvalQuestion(
    id: 'q_fm_1',
    dimension: EvalDimension.fineMotor,
    stem: '准备 10 粒小珠子和一个瓶口较窄的瓶子，让孩子用拇指和食指捏起放入瓶中。',
    guidance: '无提示放入 8 粒以上。',
  ),
  EvalQuestion(
    id: 'q_fm_2',
    dimension: EvalDimension.fineMotor,
    stem: '让孩子把 4 块积木一块一块向上叠高。',
    guidance: '无提示叠起 4 块。',
  ),
  EvalQuestion(
    id: 'q_fm_3',
    dimension: EvalDimension.fineMotor,
    stem: '给孩子纸和笔，示范画一条横线，让孩子模仿画线。',
    guidance: '无提示画出接近的线。',
  ),
  EvalQuestion(
    id: 'q_fm_4',
    dimension: EvalDimension.fineMotor,
    stem: '给孩子一本薄绘本，让他一页一页翻 3 页。',
    guidance: '无提示翻 3 页。',
  ),
];

/// 六维得分（规格 §5.2）：每题按 [evalScore] 计分，每维取 4 题算术平均；
/// 未作答的题按 F（0.3）处理。
///
/// 依赖题库，故与题库同文件，避免 `core` 反向依赖 `features`。
List<double> evalDimensionValues(Map<String, PromptLevel> answers) {
  return [
    for (final dimension in EvalDimension.values)
      _dimensionAverage(dimension, answers),
  ];
}

double _dimensionAverage(
  EvalDimension dimension,
  Map<String, PromptLevel> answers,
) {
  final questions = evalQuestions
      .where((q) => q.dimension == dimension)
      .toList();
  if (questions.isEmpty) return 0.0;
  var sum = 0.0;
  for (final question in questions) {
    sum += evalScore(answers[question.id] ?? PromptLevel.f);
  }
  return sum / questions.length;
}
