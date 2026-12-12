/// 强化物（家长从清单里挑 2~3 样孩子当下真想要的东西，规格 §5.2）。
class Reinforcer {
  const Reinforcer({required this.id, required this.name});

  final String id;
  final String name;
}

/// 一期默认清单（家长可在要哪个任务里改选；二期可加自定义）。
const List<Reinforcer> defaultReinforcers = [
  Reinforcer(id: 'r_biscuit', name: '饼干'),
  Reinforcer(id: 'r_bubble', name: '泡泡'),
  Reinforcer(id: 'r_car', name: '小汽车'),
  Reinforcer(id: 'r_yogurt', name: '酸奶'),
  Reinforcer(id: 'r_blocks', name: '积木'),
  Reinforcer(id: 'r_video', name: '动画片'),
  Reinforcer(id: 'r_ball', name: '球'),
  Reinforcer(id: 'r_sticker', name: '贴纸'),
];
