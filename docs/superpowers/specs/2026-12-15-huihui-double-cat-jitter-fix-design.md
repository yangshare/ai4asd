# ai4asd 游戏灰灰双猫与动画抖动修复设计

- 日期：2026-12-15
- 状态：已评审（设计对话确认：S6 方案 A、idle 节奏方案 A、换帧修复方案 A）
- 上游规格：`docs/superpowers/specs/2026-12-15-game-module-design.md` §6.1（g1 S6 奖励）、§2 AssetManager（灰灰序列帧播放器）
- 范围：仅修复游戏模块 g1 S6 出现两只灰灰，以及灰灰序列帧播放时的闪烁/抖动；不改玩法、判定、音频、记录与进度

## 1. 背景与问题

真机验收截图（g1「我想要」S6 奖励画面）与模拟器录屏复现确认了三个缺陷：

1. **g1 S6 同时显示两只灰灰**：
   - `lib/features/games/g1/g1_screen.dart` 顶部灰灰区常驻 `HuihuiPlayer`（`left: 760, top: 10, size: 300`）在 S6 时 `animId` 切为 `happy` 但**仍然显示**；
   - `_rewardOverlay()` 又在 `(760, 200)` 额外渲染一只 `HuihuiPlayer(animId: 'dance', size: 400)`；
   - 两只上下叠在一起。上游规格 S6 为「泡泡雨粒子 + 灰灰 happy/dance 动画」，应只有一只灰灰。
2. **换帧时灰灰闪没**：
   - `HuihuiPlayer.build` 每帧使用新的 `ValueKey('huihui-frame-$_anim-$index')` 重建 `GameAssetImage`，新 `Image` 元素首次解析/解码是异步的，解码完成前该帧空白；
   - 录屏显示进入 S6 后约 1 秒内两只灰灰反复「出现→消失→出现」；
   - 帧素材为 960×960 PNG，按原尺寸解码每帧约 3.7MB，一轮游戏内灰灰帧合计超过 Flutter 默认 100MB 图片缓存上限，后续还可能被淘汰后重新解码再闪。
3. **idle 待机动画 6Hz 抽搐**：
   - 指导文档表 9 定义 `huihui_idle` 为「2 帧呼吸循环」；播放器统一按 12fps 循环，即每秒切换 6 次；
   - 两帧姿态差异明显（尾巴/手臂位置不同），待机时灰灰看起来一直在快速抖动；游戏首页、g1–g5 均受影响。

## 2. 目标

- g1 S6 奖励画面只有一只灰灰，位于原顶部灰灰区（位置/尺寸不变），动画为 `happy` 一次 → `dance` 循环；礼花保留。
- 灰灰序列帧播放换帧不再出现空白帧/闪烁，首次播放也平滑；解码内存显著降低。
- `idle` 两帧呼吸循环改为 1 秒/帧（2 秒一个周期），其他动画保持 12fps。
- 其他游戏的界面、布局、动画触发时机与既有行为不变；未知动画/缺图占位与 `reportMissing` 行为不变。

## 3. 方案与接口

### 3.1 g1 S6 单只灰灰（方案 A）

- `G1Screen`：
  - 顶部灰灰区那只常驻 `HuihuiPlayer` 在 S6（`c.state == G1State.s6`）时：
    - `animId` 保持现有表达式 `c.vocal || c.state == G1State.s6 ? 'happy' : 'idle'`；
    - 新增 `afterAnimId: inReward ? 'dance' : null`。
  - `happy` 为非循环动画（8 帧，约 0.67 秒），播完由 `HuihuiPlayer` 现有 `_onTick` 逻辑切到 `afterAnimId`（`dance` 循环）。
  - 若 S4 已点「听到啦」（`vocal == true`）并已播完 `happy`，进入 S6 时 `afterAnimId` 由 `null` 变为 `'dance'` 且 `_finished == true`，走现有 `didUpdateWidget` 分支直接切 `dance`。
  - S6 结束进入下一 trial（S1）或 Bye 时 `afterAnimId` 回到 `null`；`animId` 变回 `idle` 时按现有逻辑切回 `idle`。
- `_rewardOverlay()`：删除第二只 `HuihuiPlayer(animId: 'dance', size: 400)`，只保留 `Positioned.fill(child: GameCelebration())`。
- 位置与尺寸不变：顶部 `(760, 10)`、`size: 300`；`GestureDetector`（`g1-huihui`）保留，重听逻辑只在 S2/S2W 生效，S6 点击无副作用。

### 3.2 灰灰帧播放稳定化（方案 A）

- `GameAssetImage`（`lib/features/games/core/assets/game_asset_image.dart`）新增可选参数：
  ```dart
  this.gaplessPlayback = false,
  this.cacheWidth, // int?
  ```
  透传给 `Image.asset`；其他调用方保持默认值不受影响。
- `GameAssetResolver`（`lib/features/games/core/assets/game_asset_resolver.dart`）新增：
  ```dart
  static const Duration huihuiDefaultFrameDuration =
      Duration(microseconds: 83333); // 12fps
  static const Duration huihuiIdleFrameDuration = Duration(seconds: 1);
  static Duration huihuiFrameDuration(String animId);
  ```
  `huihuiFrameDuration`：归一化后 `idle` 返回 1 秒/帧，其余返回 `huihuiDefaultFrameDuration`。
- `HuihuiPlayer`（`lib/features/games/core/assets/huihui_player.dart`）：
  - 去掉每帧变化的 `ValueKey('huihui-frame-$_anim-$index')`，让同一个 `GameAssetImage`/`Image` 元素原地更新 provider；
  - 传 `gaplessPlayback: true`：新帧解码完成前保留旧帧，不再出现空白；
  - 解码尺寸 `_decodePx = (widget.size * 1.5).round().clamp(256, 960)`，传 `cacheWidth: _decodePx`；
  - 初始依赖就绪与每次 `_switchAnim` 时调用 `_precacheFrames()`：对当前动画所有帧执行
    `precacheImage(ResizeImage(AssetImage(path), width: _decodePx), context, onError: (_, _) {})`（忽略错误，缺图仍由 `Image` 的 `errorBuilder` 上报占位）；`ResizeImage` 与 `Image.asset(cacheWidth:)` 使用同一缓存 key，命中后换帧同步完成；
  - `_onTick` 帧号改为 `(elapsed.inMicroseconds / GameAssetResolver.huihuiFrameDuration(_anim).inMicroseconds).floor()`；循环/一次性/`afterAnimId` 逻辑不变；
  - 空帧表（未知动画）仍停 ticker 并渲染 `GamePlaceholder`；缺帧仍由 `GameAssetImage.errorBuilder` 渲染占位并 `reportMissing`。

## 4. 边界与不变项

- 其他游戏（g2–g5）、游戏 Home、统一壳 Welcome/Reward/Bye 覆盖层的布局与行为不变；Shell 覆盖层的暗色遮罩背景属既有设计，本次不改。
- `dance` 仍为循环播放（12 帧，12fps），`happy`/`clap`/`eat`/`encourage`/`sleepy`/`walk` 仍一次性播完停末帧；仅 `idle` 改为 1 秒/帧。
- `GameCelebration` 礼花、`sfx_reward_jingle.wav` 奖励曲、S6 10 秒计时与后续流转不变。
- 灰灰点击重听、事件写入、进度结算均不变。
- `GameAssetImage` 其他调用方默认 `gaplessPlayback: false`、`cacheWidth: null`，行为不变。

## 5. 文件与测试

### 5.1 修改

- `lib/features/games/core/assets/game_asset_image.dart`：新增 `gaplessPlayback`、`cacheWidth` 可选参数。
- `lib/features/games/core/assets/game_asset_resolver.dart`：新增 `huihuiFrameDuration` 及常量。
- `lib/features/games/core/assets/huihui_player.dart`：稳定 Image 元素、gaplessPlayback、缩小解码、预解码、帧时长。
- `lib/features/games/g1/g1_screen.dart`：S6 常驻灰灰 `afterAnimId: 'dance'`；`_rewardOverlay()` 只保留礼花。

### 5.2 测试

- `test/games/game_asset_resolver_test.dart`：
  - `huihuiFrameDuration`：`idle`/`huihui_idle` 为 1 秒；`happy`/`dance` 等为 12fps（83333µs）。
  - 更新「HuihuiPlayer didUpdateWidget 响应 afterAnimId 变化」：改用 `GameAssetImage.assetRef` 断言当前帧路径（不再依赖 `huihui-frame-*` key）。
  - 新增「HuihuiPlayer idle 按 1 秒/帧循环」：pump 900ms 仍为 `huihui_idle_0001.png`，1100ms 为 `huihui_idle_0002.png`，2100ms 回到 `huihui_idle_0001.png`。
  - 新增「HuihuiPlayer 非 idle 仍按 12fps」：`clap` 在 600ms 时停在末帧 `huihui_clap_0006.png`（沿用现有断言方式）。
  - 新增「HuihuiPlayer 渲染参数」：`Image.gaplessPlayback == true`，provider 为 `ResizeImage` 且 `width == (size * 1.5).round().clamp(256, 960)`。
- `test/games/g1_screen_test.dart`：
  - S6 时 `find.byType(HuihuiPlayer)` 恰好 1 个；其 `animId == 'happy'`、`afterAnimId == 'dance'`；
  - `GameCelebration` 仍存在；
  - pump 约 700ms 再 pump 一帧（让 `afterAnimId` 的 post-frame 切换生效）后当前灰灰帧为 `huihui_dance_0001.png`，再 pump 100ms 进入下一 dance 帧。

### 5.3 回归

- `flutter analyze` 无问题；
- `flutter test --concurrency=1` 全绿。

## 6. 验收标准

1. g1 进入 S6 奖励时画面只有一只灰灰（顶部灰灰区原位），先播一次 `happy`，随后循环 `dance`，礼花与奖励曲保留；
2. 灰灰动画播放过程中不再出现整只消失/闪烁的空白帧；
3. 游戏首页与各游戏待机灰灰以约 2 秒一个周期缓慢呼吸，不再快速抽搐；其他动画仍为 12fps；
4. 未知动画、缺图仍显示占位并记录 `manifest_missing.log`；
5. 既有测试全绿，其他游戏与统一壳覆盖层行为无变化。
