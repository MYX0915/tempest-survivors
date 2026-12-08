# 天灾幸存者 · 0.2.300 试玩验收交接

这份交接包用于人工验收。它不是 Steam 安装包，也不代表游戏已发布。先解压外层交接包，再按目标平台分别解压试玩包和验收工具包。只验收 Windows 或 macOS 时，不需要解压另一平台的试玩包。

| 文件 | 用途 |
| --- | --- |
| `desktop/TempestSurvivors-windows-x64.zip` | Windows x64 试玩包。解压后保留 EXE 与 PCK 在同一目录。 |
| `desktop/TempestSurvivors-macos.zip` | macOS 试玩包。本地临时签名，未经过 Apple 公证。 |
| `qa/TempestSurvivors-Windows-QA.zip`、`qa/TempestSurvivors-macOS-QA.zip` | 平台专用验收工具，包含只读文件检查、图形验收说明及隔离存档检查。 |
| `qa/TempestSurvivors-Balance-QA.zip` | 四图人工平衡测试、帧时间采集和全解锁时长汇总。 |
| `windows-depot-manifest.json` | 本地候选版 Windows 文件清单，用于核对解压或安装目录。它不是 Steam 构建配置。 |
| `ACCEPTANCE-zh-CN.md` | 人工验收记录。按实际结果填写；没有执行的项目保留「未测」。 |
| `evidence/` | 同批构建的无界面报告，只作附件，不填入人工结果栏。 |

## 先校验，再试玩

核对外层 ZIP 名称旁的 `.zip.sha256`。macOS 在文件所在目录执行 `shasum -a 256 -c TempestSurvivors-Handoff-0.2.300.zip.sha256`；Windows 用 `Get-FileHash -Algorithm SHA256` 计算 ZIP 哈希并与校验文件第一列比较。解压后，`release-index.json` 列出每项内容的文件大小和 SHA-256。校验用于确认收到的文件没有缺失或损坏，不代替发行签名。

根据平台工具包的 `README-zh-CN.txt` 做只读检查，将预期版本设为 `0.2.300`。Windows 可用交接包内的 `windows-depot-manifest.json` 进行内容比对。只读检查不打开窗口；需要画面时，由验收者自行运行带 `--launch` 的指令。所有测试使用独立测试档，不删除、移动或覆盖正式存档。

## 手动验收顺序

1. 先在目标机器核对 960×540 和 1920×1080：像素战场不模糊，菜单、HUD 和升级卡的中文可读，移动时没有明显抖动或裁切。
2. 用真实扬声器或耳机核对音频；用键盘和实体手柄完成移动、引导、选卡、暂停及退回大厅。记录典型对局和北境后段冰墙场景的帧时间。
3. 按独立平衡包完成四图人工矩阵。单独用一个新档完成全解锁，记录开局无存档报告、真人时段及首次全解锁后的快照；不得用自动回放计时。
4. 从正常游戏录制至少五张 1920×1080 实际玩法截图，以及含实战画面和音轨的预告片。完成文件解码预检和人工核对。
5. Steam 私有分支由有权限的人员部署。用真实客户端验证全新安装、从上版更新和更新后读档，再按平台审核流程提交。不在验收记录或日志中附账号凭据。
