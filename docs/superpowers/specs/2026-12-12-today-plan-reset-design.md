# 今日计划重置 · 设计文档

- 日期：2026-12-12
- 状态：设计已评审通过，待写实现计划
- 上游规格：`2026-12-12-ai4asd-daily-coach-design.md`（本文是其 §5 今日计划的补充）

---

## 1. 一句话

今日计划页增加「重置今日计划」：把今天当作没练过——清掉进度与今天的训练记录，词不变，从头再练一遍。

## 2. 背景与动机

两个真实场景：

1. **点错了**：家长误点「跳过顺延」，或在「认一认」里手滑把某个词判成「说对了」，今天的进度和记录就脏了，没有退路；
2. **App 测试阶段**：开发中需要反复走「今日计划 → 认一认 → 要哪个 → 结算」全流程，每次都要手工清数据。

上游规格没有退出机制，因为当时假设「一天只有一份计划、做完就收工」。这个补充不改变该原则：重置不是「再来一轮」的诱惑，而是**纠错与测试工具**，藏在 AppBar 的 ⋮ 菜单里，不在孩子的主动线上。

## 3. 决策记录

| 决策点 | 结论 | 理由 |
|---|---|---|
| 重置的深度 | **彻底清空**：进度 + 今日完成记录 + 今天的 `PracticeEvent` | 掌握判定（连续 2 次 P → 已掌握）从记录推导；只清进度会留下点错的那次 P，重做还会把同一天数据叠加成两遍 |
| 入口位置 | 今日计划页 AppBar 的 ⋮ 菜单 | 未开始 / 进行中 / 已跳过 / 已完成（完成页仍带同一 AppBar）四种状态都能用，只实现一处 |
| 防误触 | 二次确认弹窗 | 孩子误点需连过两关；单用户自用 App 不需要再叠家长算术门禁 |
| 实现结构 | 扩 `RecordStore.deleteDay` + `TodayController.resetToday()` | 改动面最小；「同一批词」由保留 `today.plan` 键明确担保，不依赖 `planFor` 重跑 |

## 4. 行为定义

**清掉的**：

- `today.sayCursor` → `0`，`today.sayDone` → `false`
- `today.mandDone` / `today.mandSkipped` → `false`，`today.mandLog` → `[]`，`today.mandReinforcers` → `[]`
- `today.completions` 中今天的 `done` → `0`（`total` 不变）
- `records/YYYY-MM-DD.json` 中**今天**的全部记录（按天文件整体删除）

**保留的**：

- `today.plan` 与 `today.day`：同一批词、同一个 dayIndex，重做的是今天这份计划
- `profile.firstDay`、`words.seedMastered`、设置项：重置不碰身份与偏好
- 今天以前的所有记录文件

**可观察结果**：词掌握状态按「删掉今天记录」重新推导（今天刚被推成「已掌握」的词退回「学习中」）；今天的任务重新可做；重新做完一遍后，今天的记录条数与第一次相同，不会翻倍。

**不做**（YAGNI）：不换词（今天的计划是 `Random(day.hashCode)` 种子生成的，重置不重跑排课）；不做撤销 / 回收站；不做家长算术门禁；不做 debug-only 开关（家长自用 App 不存在"正式用户"，测试便利与纠错便利同一个人受益）。

## 5. 实现设计

### 5.1 `RecordStore.deleteDay`（`lib/core/record/record_store.dart`）

```dart
/// 删除某天的记录（重置今日计划用）：当天文件不存在视为成功。
Future<void> deleteDay(String day);
```

- `JsonRecordStore`：目标文件存在则删除，不存在直接返回。**不走** `.bad` 隔离——隔离是给损坏文件保留现场的，这里是主动丢弃。
- `InMemoryRecordStore`（`test/support/test_data.dart`）：`events.removeWhere((e) => e.day == day)`。

接口与现有 `loadRange` / `append` 同粒度（按天），将来换 SQLite 只改实现。

### 5.2 `TodayController`：抽 `_load` + 新增 `resetToday`

`build()` 现在做两件事：watch 词库、组装 `TodayState`。抽出组装部分，让重置复用同一条加载路径：

```dart
@override
Future<TodayState> build() async {
  ref.keepAlive();
  final bank = await ref.watch(wordBankProvider.future);
  return _load(bank);
}

/// 组装今日状态（原 build() 的主体，行为不变）。
Future<TodayState> _load(WordBank bank) async { /* … 原 build() 剩余部分 … */ }
```

`ref.watch(wordBankProvider.future)` 留在 `build()` 里，保持「词库变化 → 今日状态重建」的依赖关系。

```dart
/// 重置今日计划：当作今天没练过（本文 §4）。
///
/// 保留 today.plan / today.day（同一批词），清进度与今天的记录后
/// 按现计划重新加载——重载走 _load 而非 invalidateSelf：界面不闪 loading，
/// 也不会瞬间回显旧的「已完成」。
Future<void> resetToday() async {
  final s = state.value;
  if (s == null || s.plan == null) return;
  final prefs = ref.read(sharedPrefsProvider);
  await prefs.setInt(StorageKeys.todaySayCursor, 0);
  await prefs.setBool(StorageKeys.todaySayDone, false);
  await prefs.setBool(StorageKeys.todayMandDone, false);
  await prefs.setBool(StorageKeys.todayMandSkipped, false);
  await prefs.setString(StorageKeys.todayMandLog, '[]');
  await prefs.setStringList(StorageKeys.todayMandReinforcers, const []);
  await _writeCompletion(prefs, s.plan!, 0);
  await ref.read(recordStoreProvider).deleteDay(s.day);
  state = await AsyncValue.guard(() => _load(s.bank));
}
```

要点：

- 复用 `_writeCompletion(prefs, plan, 0)`：完成数归零、30 天裁剪逻辑与日常打卡同一条路径，避免第二套写法；
- `_load` 里 `loadRange` 已读不到今天的记录，词状态回退、`recentEvents` 变干净都是既有逻辑的副产物；
- `_readSavedPlan` 命中保留的 `today.plan` 键，因此不会触发 `planFor` 重排；
- `AsyncValue.guard` 兜住加载异常：失败时 `state` 变 `AsyncError`，今日页显示既有的「加载失败 + 重试」，不会静默卡在旧状态。

### 5.3 交互（`lib/features/today/today_screen.dart`）

AppBar 的 actions 在「家长中心」之后追加 `PopupMenuButton`（⋮），唯一菜单项「重置今日计划」。

```dart
PopupMenuButton<String>(
  tooltip: '更多',
  onSelected: (_) => _confirmReset(context, ref),
  itemBuilder: (context) => [
    const PopupMenuItem(value: 'reset', child: Text('重置今日计划')),
  ],
)
```

- `ref.watch(todayProvider).value?.plan == null`（首次引导 / 加载中 / 加载失败）时**不显示**该菜单按钮，避免在无计划状态下点出无意义的确认框；
- 确认框文案（写清「不可恢复」与「词不变」，防止家长误以为会换一批词）：

  > 标题：重置今日计划？
  > 内容：今天已完成的进度和训练记录将被删除，且无法恢复。今天的词不变，会从头再练一遍。
  > 按钮：[取消] [确认重置]

- 确认后 `await resetToday()` → SnackBar「今日计划已重置」。完成页共用同一 AppBar，所以做完之后同样能从 ⋮ 重来；重置后 `isComplete` 变 false，页面自动回到任务卡视图。

## 6. 边界与错误处理

| 情况 | 行为 |
|---|---|
| 记录文件不存在 | `deleteDay` 静默成功（首次使用当天、或今天还没判定过任何一次） |
| 重复确认重置 | 幂等：再清一次空进度、再删一次不存在的文件，结果相同；不需要加锁 |
| 加载失败 | `AsyncValue.guard` → `AsyncError`，走今日页既有的错误视图与「重试」 |
| 首次引导中（`plan == null`） | 菜单按钮不显示 |
| 跨零点时重置 | 删的是 `state.day` 那天的记录；随后 `_load` 按既有跨天语义重算新一天的计划（上游规格 §12「未完成不结转」不变） |
| 重置时孩子正停在认一认 / 要哪个页 | 不可能：入口只在今日计划页，任务页进入时会各自重置会话 |

## 7. 测试策略

沿用现有分层（纯函数 / controller / widget / 端到端）：

| 对象 | 用例 |
|---|---|
| `RecordStore.deleteDay` | 删除后 `loadRange` 读不到当天记录、其他日期不受影响（Json 实现）；文件不存在不抛异常；InMemory 只清当天 |
| `TodayController.resetToday` | 做完 say（游标走满）+ mand（8 轮）后重置 → `say.cursor == 0`、`say.done == false`、`mand.done == false`、`mandLog` 空、`completions[今天].done == 0`、store 里今天 0 条事件；重置前刚被推成 `mastered` 的词回退为 `learning`；重置后 `plan` 与重置前是同一份（词序一致） |
| `today_flow_test`（端到端，最能证明需求） | 全流程完成 → ⋮ → 确认重置 → 三件事重新可做 → 再完成一遍 → 今天记录仍是 8+8 条而非 16+16（不重复计数） |
| widget | 确认框的「取消」不改变任何状态（仍显示完成页）；首次引导时不显示 ⋮ 按钮 |

## 8. 改动清单

| 文件 | 改动 |
|---|---|
| `lib/core/record/record_store.dart` | 接口加 `deleteDay` |
| `lib/core/record/json_record_store.dart` | 实现 `deleteDay` |
| `test/support/test_data.dart` | `InMemoryRecordStore` 实现 `deleteDay` |
| `lib/features/today/today_controller.dart` | 抽 `_load(bank)`；新增 `resetToday()` |
| `lib/features/today/today_screen.dart` | AppBar ⋮ 菜单 + 确认框 + SnackBar |
| `test/record_store_test.dart` | 补 `deleteDay` 用例 |
| `test/today_controller_test.dart` | 补 `resetToday` 用例 |
| `test/today_screen_test.dart` | 补菜单与取消用例 |
| `test/today_flow_test.dart` | 补「完成 → 重置 → 再完成」不重复计数用例 |
