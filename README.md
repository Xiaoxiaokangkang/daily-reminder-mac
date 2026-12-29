<p align="center"><img src="assets/AppIcon.png" width="128" alt="每日提醒 · 今日圆贴"></p>

# 每日提醒 · Daily Reminder for Mac

一张可以停在屏幕边缘的中文日历和待办清单。用回车记下下一步，拖动调整顺序，明天回来时能看到尚未完成的事。支持离线使用，无需账号或后端。

<p align="center"><img src="assets/preview.png" alt="纸笺界面，展示月历、五条示例任务和今日一句" width="320"></p>

## 快速试用

**只看界面**　下载源码，直接用浏览器打开 [desktop-sidebar.html](desktop-sidebar.html)。浏览器使用自己的 localStorage，切换浏览器、移动文件或清除站点数据可能影响记录。浏览器版与 Mac 版不共享数据。

**使用 Mac 浮窗**　需要 macOS、Swift 6 和 macOS SDK。未安装开发工具时先运行 `xcode-select --install`。在解压后的仓库根目录执行以下命令。

```bash
bash macos/build.sh
open "./每日提醒社区版.app"
```

构建使用系统 AppKit、WebKit 和 SQLite，无需安装第三方运行库。脚本会在仓库根目录生成本机临时签名的应用，未经过公证。再次构建前请退出旧进程。建议使用同一台 Mac 上的同一份应用，避免多个实例同时编辑。

## 用法

| 想做的事 | 操作 |
| --- | --- |
| 安排任务 | 点击今天或未来日期，输入后按回车或点加号。未提交的输入不会保存 |
| 调整顺序 | 拖动任务左侧手柄，或聚焦手柄后按上下键 |
| 回顾进度 | 点过去的日期查看历史。未完成项自动顺延，↺ 标记原计划日 |
| 操作浮窗 | 拖标题栏靠近左右边缘停放，右击菜单栏清单图标切换置顶 |
| 收起与恢复 | ⌘W 或 ⌘M 收起，点 Dock 图标找回。⌘0 恢复默认尺寸，⌘Q 退出 |
| 更换提示 | 在「今日一句」中向前或向后浏览，内置 [157 条选句](QUOTES.md) |

## 数据与恢复

Mac 版将任务存储在 `~/Library/Application Support/org.dailyreminder.community/` 下。无需把数据库放进源码目录。

- `tasks.sqlite3` 保存任务、历史版本和排序。更新前检查原快照，提交成功后再刷新列表。
- `Backups/daily-YYYY-MM-DD.json` 是当天最新的成功备份。同一天继续修改会更新这份文件，保留近 30 个自然日。应用没有运行时不会补做每日备份。任务历史本身没有 30 天限制。
- 通过「数据 → 查看保存状态」核对备份。用「导出全部任务」将明文 JSON 另存到可信设备。本地备份无法防止整机丢失。
- 「从备份恢复」会校验文件，确认后**替换全部任务**。当前库可读时先生成单独的恢复前副本。导出不含窗口偏好、每日提示位置或输入草稿。

## 从源码修改

| 入口 | 职责 |
| --- | --- |
| [desktop-sidebar.html](desktop-sidebar.html) | 样式、日历、任务规则、每日提示和浏览器存储 |
| [macos/main.swift](macos/main.swift) | 原生窗口、菜单栏和快捷键 |
| [macos/DataMenu.swift](macos/DataMenu.swift) | 页面与本地数据库交互，导出、确认恢复 |
| [macos/TaskStore.swift](macos/TaskStore.swift) | SQLite 事务、快照比较、备份轮换和损坏库保留 |

修改每日一句可编辑 HTML 中的 `QUOTES` 数组，为每条提供稳定的数字 `id`、文案 `t` 和标签 `a`。未核实出处的内容不署名。编辑后运行 `node tests/collection.cjs --write` 更新选句清单，改动条数后同步调整测试。修改 HTML 后重新构建 App。

开发独立衍生版本时，同时修改 `macos/build.sh` 中的应用标识和 `macos/DataMenu.swift` 中的数据目录，避免相互覆盖。请勿提交个人任务、导出文件、备份或含真实信息的截图。

## 测试

在仓库根目录运行。桌面测试需要已登录的 Mac 图形会话，使用临时标识、独立存储和虚构数据。

```bash
bash tests/storage.sh
bash macos/build.sh --test
node tests/baseline.cjs
node tests/collection.cjs
```

浏览器回归测试还需要 Node.js、Playwright 和本机 Google Chrome。示例预览图由隔离的浏览器测试生成。

```bash
npm install --no-save --package-lock=false playwright
node tests/dates.cjs
PAPER_PREVIEW=assets/preview.png node tests/paper.cjs
node tests/sort.cjs
node tests/quotes.cjs
```

验证范围包括按日计划、历史、排序、提示去重、数据库写入、备份轮换和应用重启。多屏、整机断电、其他 macOS 版本及真实系统文件选择器仍需自行验证。

## 代码与选句

程序代码采用 [MIT 许可证](LICENSE)。[157 条选句](QUOTES.md)和 HTML 中的对应文案不随代码授予 MIT 许可。请按清单区分署名原文、编辑改写、个人摘记和出处待核的文字。如需单独使用或再发布这些文字，请自行核对来源和授权。

## 应用图标

「今日圆贴」采用松石绿底、暖白纸贴和勾选标记。[SVG 源文件](assets/AppIcon.svg) · [PNG 预览](assets/AppIcon.png) · [macOS 图标](assets/AppIcon.icns)

常规构建会直接打包 ICNS。仅当修改矢量图后，才需要在安装了 Google Chrome 和 Playwright 的 Mac 上运行 `node macos/render-icon.cjs`，然后执行 `bash macos/build.sh` 重新构建。
