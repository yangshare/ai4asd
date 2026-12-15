# ai4asd dev → main 集成设计（补练 + 判定锚定 + ticker 修复）

- 日期：2026-12-15
- 状态：设计已确认（合并方式 = 网页建 PR；推送前不重新构建 APK）
- 上游规格：`2026-12-14-step3-closeout-design.md` §7（合并与真机验收）、`2026-12-15-practice-verdict-anchor-design.md`
- 范围：仅做版本控制层面的集成（push dev + 由用户网页建 PR 合入 main）；不改任何生产代码

---

## 1. 背景

`dev` 分支上的补练功能、旧课程墙清理、跨回合给提示的 ticker 崩溃修复与判定反馈图标锚定均已实现并通过终审，但**全部只存在于本地 / `origin/dev`，`main` 一行都没有**：

| 事实 | 证据 |
|---|---|
| `dev` 领先 `origin/dev` 7 个提交 | `git log origin/dev..dev` |
| `origin/dev` 领先 `main` 17 个提交；`dev` 领先 `main` 24 个提交 | `git rev-list --count` |
| `main` 无 `lib/features/practice/` 目录 | `git ls-tree main --name-only lib/features/` |
| `main` 的 router 仍是 `/library` → 旧课程墙 `HomeScreen` | `git show main:lib/app/router.dart` |
| `main` 上 `tap_select_template` 仍是 `SingleTickerProviderStateMixin`（崩溃未修） | `git grep main -- lib/` |

即：`main` 当前是「旧课程墙 + 会崩的听指令」，不可交付。

## 2. 目标与成功标准

**目标**：把 `dev` 的 24 个提交安全送到 `main`，使主干可交付。

**成功标准**

1. `origin/dev` == 本地 `dev`（7 个提交全部推送）；
2. `main` 包含补练功能、判定图标锚定与 ticker 修复（`git grep main` 可查到 `TickerProviderStateMixin` 与 `lib/features/practice/`）；
3. 推送前后 `flutter analyze` clean、`flutter test --concurrency=1` 全绿；
4. 工作区干净，无未提交改动。

## 3. 非目标

- **真机验收**（第 3 步附录 A 10 项 + 补练 4 题型 + 判定锚定位置 + 听指令跨回合给提示）：合并后另行执行；
- **重新构建 debug APK**：用户明确本次不构；现存 APK（12-14 23:55）早于 12-15 锚定改动，构建与安装留到真机验收阶段；
- **C 类小遗留**：`VerdictBadge` 三条断言（`ignoring` / 边界可见性 / 候选卡 label 唯一）、布局规格 §6.2 同步、401 个计划复选框回填、README 首段「脚手架 / 内容包架构」旧口径；
- **D 类二期功能**：档位 1/3 词库、家长录音、ASR、`ReportWriter` 接大模型、拍照生成词卡、听指令线下模式、release 签名、30 天试用验证；
- 改写历史（rebase / squash / amend）：一律不做。

## 4. 推送范围

`origin/dev..dev` 的 7 个提交原样推送，不 squash、不改写：

```
c5b5b31 feat(practice): 拖一拖判定图标锚定到已配对目标区
6c6268d feat(practice): 认一认判定图标锚定到图卡
2e64936 feat(practice): 听一听判定图标锚定到被点卡
92e61c9 feat(practice): 找一找判定图标锚定到被点卡
e061a02 feat(practice): 新增 VerdictBadge 并向模板透传判定
f4a6eb2 docs(plan): 任务标题统一为 Task N 以匹配 SDD 工具
443bcdc docs(plan): 补判定反馈图标锚定实现计划
```

**理由**：每个提交对应一个可独立 `git revert` 的改动单元；`main` 已采用 PR #1 / #3 的 merge commit 风格，保留线性历史便于日后按提交回滚。

本规格文档自身作为第 8 个提交一并推送。

## 5. 合并方式

沿用 `2026-12-14-step3-closeout-design.md` §7 已定决策：

- 仓库无 CI 配置（无 `.github/`），本机无 GitHub CLI，**不安装新工具**；
- 推送 `dev` 后，由用户在网页打开
  `https://github.com/yangshare/ai4asd/compare/main...dev?expand=1`
  点击 **Create pull request** 并 **Merge pull request**（merge commit，沿用 PR #1 / #3 风格）；
- 合并前需确认 `main` 与 `dev` 无冲突——两者自 `087bed9`（PR #3 合并前的 dev 末梢）分叉，`main` 侧只有 3 个 merge commit（`0ebdf19` / `41c3498` / `fd719c3`），`dev` 侧为线性提交，预期无冲突。

## 6. 验证

推送前（已执行，结果见 §8）：

```powershell
flutter analyze                  # No issues found
flutter test --concurrency=1     # 354/354 全绿
git status --porcelain           # 空
```

推送后：

```powershell
git rev-parse origin/dev dev     # 两者一致
git rev-list --count main..origin/dev   # 预期 25（24 + 本规格提交）
```

合并后：

```powershell
git fetch origin
git grep -n TickerProviderStateMixin origin/main -- lib/   # 应命中 tap_select_template
git ls-tree origin/main --name-only lib/features/practice/ # 应有 practice 目录
```

## 7. 风险与回滚

| 风险 | 处置 |
|---|---|
| 推送后 `main` 的 PR 出现冲突 | 冲突只可能来自 `main` 侧 3 个 merge commit；如出现，在 `dev` 上 `git merge origin/main` 解决后再推，不在 `main` 上直接改 |
| 合并后发现功能回归 | 按提交粒度 `git revert`（§4 每个提交独立），不影响其他改动 |
| 合并后发现 `main` 构建失败 | 真机验收阶段构建 APK 时暴露；本次不预构建，回归由验收阶段承接 |
| `share_plus` 构建触发 KGP 未来兼容警告 | 非致命，已在第 3 步记录 |

## 8. 推送前基线（2026-12-15 实测）

- `flutter analyze`：**No issues found**（4.0s）
- `flutter test --concurrency=1`：**354/354 全绿**（01:15）
- `git status --porcelain`：空（工作区干净）
- `dev` = `c5b5b31`；`origin/dev` = `b907de6`；`main` = `origin/main` = `fd719c3`
- 分叉点 `git merge-base main dev` = `087bed9`
- 已知非阻塞项：`progress_screen_test.dart:271` 在默认并发下偶发失败（该行是导出测试的轮询循环，串行稳定通过）
