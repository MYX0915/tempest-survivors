# SteamPipe 预览与私有试玩验收

## 生成本地预览目录

在 macOS 用 Godot 4.5.1 stable 导出 Windows 包。打包需要 Python 3.9 或更新版本。在仓库根目录运行，版本号取自 `project.godot`，输出目录必须不存在。

准备发布候选前先通过[无界面源码回归](desktop-build.md#无界面源码回归)。源码回归、导出包自检和私有分支实机验收是不同的检查，不互相替代。

```sh
./tools/build_desktop.sh windows
python3 tools/stage_steam_preview.py \
  --windows-zip builds/TempestSurvivors-windows-x64.zip \
  --version '<游戏版本>' \
  --output builds/steam-preview
```

- `content/windows/` 是 Windows x64 depot 的内容根目录。保留同目录下的 `TempestSurvivors.exe` 与 `TempestSurvivors.pck`。随包提供第三方许可证和 UTF-8 简体中文说明 `PLAYTEST-zh-CN.txt`。
- 生成预览前，脚本只读核对 Windows PCK 内嵌的游戏版本；加入 macOS 时，还核对待分发应用副本的 `Info.plist` 与独立 PCK 内嵌版本。任一版本与 `--version` 不符，或 PCK 缺失、项目配置缺失或损坏时，不生成预览目录，不启动游戏或 Godot。`manifest.json` 记录核对后的版本、源 ZIP 的 SHA-256、启动路径和每个发布文件的 SHA-256；它不进入 depot。
- 未提供 Steamworks ID 时只生成 `scripts/app_build_preview.vdf.template`。取得真实 ID 后，在新目录重跑并传入 `--app-id` 与 `--windows-depot`，即可生成带 `Preview=1` 的 VDF。配置不含 `SetLive`，脚本不调用 SteamCMD、不登录、不上传。
- 如需加入 macOS，提供同版本已签名并附有 Apple 公证票据的 `TempestSurvivors.app`（`--macos-app`）；使用真实 ID 时另外提供不同的 `--macos-depot`。脚本校验副本的签名、公证票据与 Gatekeeper 判定，失败时不保留输出目录。本地临时签名的试玩包不满足此条件。[Steamworks 平台要求](https://partner.steamgames.com/doc/store/application/platforms)

转交预览目录或准备执行预览前，用以下命令只读核对：

```sh
python3 tools/stage_steam_preview.py --verify-only builds/steam-preview \
  --version '<游戏版本>' \
  --windows-zip builds/TempestSurvivors-windows-x64.zip
```

检查覆盖待发货文件清单、SHA-256、已分拣的各平台 PCK 版本，以及 VDF 的预览标志和 depot 映射。待发货目录中的额外文件、符号链接、文件改动或 VDF 偏离生成格式都会被拒绝；有问题时从原试玩包重新生成，不手改 VDF。

交接预览时传入原始 Windows ZIP 及同目录的 `.zip.sha256`。除核对源 ZIP 的 SHA-256 是否与发布清单一致，工具还逐项比对 ZIP 内的八个文件与待发货文件。报告的 `windows_source_verified: true` 表示比对通过。不提供 `--windows-zip` 时仍可检查预览目录，报告为 `windows_source_verified: false`；这只能证明目录与其清单一致。

`template: true` 表示仍是占位模板，不能交给 SteamCMD。检查不启动游戏或 Steam，不确认账号对 App ID 和 Depot ID 的权限，不替代签名、公证或服务端映射验收。

## Steamworks 配置

1. 分别将 Windows depot 和 macOS depot 的操作系统限制设为对应平台。Windows 启动项为 `TempestSurvivors.exe`，macOS 启动项为 `TempestSurvivors.app`；启动项同样限制平台。不配置未验收的平台。
2. 使用授权的构建帐号在 SteamCMD 会话中运行 `run_app_build` 并指定生成的预览 VDF。对比 SteamPipe 生成的映射清单与本地 `manifest.json`。预览用于验证映射，不产生公开发行。不要将凭据放入脚本、命令示例或日志。[SteamPipe 构建与预览](https://partner.steamgames.com/doc/sdk/uploading#advanced_build_scripts)
3. 需要从 Steam 客户端安装时，使用经授权的独立构建安排和密码保护的测试分支。先在私有分支完成验收，不在默认分支试跑。

## 发布前的实机验收

Windows x64 至少用一台原生 Windows 机器从测试分支全新安装。macOS 如在首发支持范围内，分别验证 Apple Silicon 与受支持的 Intel Mac。记录平台、版本、显卡和输入设备，逐项核对：

Windows 原生自动检查使用独立[验收工具](desktop-build.md#windows-x64-原生验收)。为安装目录传入本批次 `--manifest`，核对实际安装文件与发布内容。将 `results.json`、启动日志和两种分辨率的战斗截图与私有分支记录一并存档。更新验收时保留上一构建，并运行跨版本读写检查；同时单独记录通过 Steam 客户端更新后读取测试进度的结果。实际手柄、音频听感和四图人工试玩也分别记录。

四图难度对照使用[人工平衡试玩流程](balance-playtest.md)，以固定种子比较角色，提交 `frame_pacing` 帧时间记录及玩家对成长、补给和预警的观察。可用独立平衡验收包检查四图配对日志是否齐全、设备与显示设置是否可比。日志检查不判定人工平衡，也不替代私有分支启动与更新验收。

可补交 Windows 原生验收工具中的固定负载压测：以 `combat_benchmark.gd` 同时开启龙卷风、洪水和跨区块模式，分别记录四图的跨区块帧。北境冰原可加测[雪女冰墙对照](performance.md#02224-北境冰墙满载对照)，保留开启前后的整帧 P95 和超预算帧数。固定负载用来定位性能瓶颈，不替代人工对局。

| 检查项 | 通过条件 |
| --- | --- |
| 启动和退出 | Steam 启动正确的游戏；包内不依赖 Godot 编辑器。战斗中和暂停后均能退出，再次启动无异常。 |
| 图形和输入 | 1080p 与至少一个较小窗口中文可读，像素战场不模糊。键盘和实际控制器都能移动、引导天灾、选升级卡并返回大厅。 |
| 音频 | 使用真实扬声器或耳机确认音乐、预警和受击声可听，静音及音量设置重启后仍生效。 |
| 存档与更新 | 使用空档完成战斗并触发结算。退出、更新测试分支后再启动，仍可读取粉尘、成就和角色记录。另在未结算的战斗中正常关窗，复读已获得的累计击杀和图鉴进度，确认没有产生额外结算或通关记录。仅在测试存档的副本上模拟主文件缺失和正文截断但仍符合配置格式的情况，核对备份回退、选图提示与下一次结算重建。不要对真实玩家存档制造故障。 |
| 性能与平衡 | 记录典型战斗和后段高密度战斗的帧时间；四图人工试玩核查难度、玩法理解和经济，不以固定种子或局部压测替代。 |

Steam 抢先体验还需要完成商店配置、Early Access 问答及 Valve 审核；商店页面只描述已经实现且可体验的内容。[Steam Early Access](https://partner.steamgames.com/doc/store/earlyaccess)

## 简体中文商店文案

以下为录入草稿。提交前按待审构建确认游戏画面、可用内容及支持平台；不要把本地成就、每日最佳或存档标成 Steam 成就、在线排行榜或 Steam 云同步。商店文案保持纯产品介绍，外部链接使用专用字段。[Steam 商店文案规则](https://partner.steamgames.com/doc/store/page/description)

### 简短描述

在一场会伤到你的天灾里，也能找到反击的机会。引导落雷、让龙卷卷过熔岩，在四张可向外围持续探索的中世纪封印地中，以自动法术和临场构筑对抗魔物潮。

### 关于这款游戏

**躲开天灾，也让魔物吃下同一击。** 落雷沿连通的水域传导，酸雨熄灭火区，龙卷掠过熔岩会留下火带。危险范围会提前标出；蓄力引导能改变下一场可引导天灾的落点。别只盯着敌人，也别站在自己引来的天灾里。

**用走位给自动法术创造机会。** 接住经验、选择升级，搭配被动让武器进化。七位可解锁角色各有初始法术和天赋；四张封印地可以向外围持续探索，走得越远也不会脱离怪潮。

**用四种方式挑战同一片荒野。** 标准局以击败最终首领为目标；深渊还要活到 30 分钟；极速试炼要求在 15 分钟前完成击杀。每日挑战使用固定的日期种子，本地保存最佳成绩。局外可以解锁地图、角色、永久强化、图鉴和游戏内成就。

### Early Access 问答

| Steamworks 问题 | 简体中文草稿 |
| --- | --- |
| 为什么选择抢先体验？ | 我们想验证不同玩家能否看懂天灾预警、敢不敢主动引导天灾，以及不同构筑在四张地图上的节奏是否合理。玩家的实战反馈将用于调整这些玩法，而不只用于排查故障。 |
| 抢先体验预计持续多久？ | 目前没有承诺结束日期。是否进入正式版，将取决于首发设备上的稳定性、预警和操作可读性，以及玩家对地图、构筑与成长节奏的反馈。 |
| 正式版计划与抢先体验有什么不同？ | 计划重点打磨不同地图的难度曲线、武器进化、画面和操作提示，处理实机性能与存档问题。未决定的玩法和平台不会作为购买承诺。 |
| 当前版本处于什么状态？ | 可游玩四张地图，解锁七位角色，使用八系武器与对应进化；包含标准、深渊、极速试炼和本地每日挑战。八种天灾可影响玩家和怪物。进度和 120 项游戏内成就保存在本地。 |
| 抢先体验结束后价格会变吗？ | **待发行负责人确认。** 不在定价方案明确前对外承诺涨价、降价或折扣。 |
| 如何让社区参与？ | 拟在 Steam 社区讨论区收集反馈。玩家可以附地图、角色、模式和时间点，说明哪个预警没看清、何时输出跟不上或怎样触发了问题；服务入口及维护计划发布前确认。不承诺固定更新周期。 |

问答须由发行负责人确认后提交；参考 [Steam Early Access 问答指南](https://partner.steamgames.com/doc/store/earlyaccess)。商店页先提交审核，再提交构建；本地准备不等于 Steam 已审核或发布。[Steam 发布流程](https://partner.steamgames.com/doc/store/releasing)

## 商店媒体采集

| 待提交项 | 交付规格 |
| --- | --- |
| 商店胶囊 | 页首 920×430、小图 462×174、主图 1232×706、竖图 748×896。用游戏标题与主视觉，小图需在缩小后仍清楚。不把宣传文案叠进基础胶囊。 |
| 游戏截图 | 至少 5 张 16:9 的实际玩法画面，最低 1920×1080。保留需要说明玩法的原生 HUD，不用概念图、测试拼图或附加广告语替代。 |
| 玩法预告片 | 首段视频以实际游玩为主。本项目交付规格为 1920×1080 横版 MP4，H.264 视频（29.97、30、59.94 或 60 FPS）、AAC 立体声（44.1 或 48 kHz）。 |

尺寸和提交要求见 [Steam 商店图像素材](https://partner.steamgames.com/doc/store/assets/standard) 与 [Steam 预告片规范](https://partner.steamgames.com/doc/store/trailer)。

### 简中胶囊草稿

四个尺寸使用同一组法师、雷击和怪物主视觉；横版将完整标题置于左侧，竖版将标题置于上方。可编辑的 SVG 和导出步骤见[胶囊源文件说明](steam-media/README.md)。PNG 位于 `builds/Steam-Store-Media-0.2.218/capsules/`，另有同版本 ZIP。它们是商店封面候选，不是实际玩法画面，不能作为截图或预告片提交。

### 实际玩法采集

手动用同一待审版本采集以下五个场景。截图和录像只用正常游玩的输出，不以无界面回放、满载压测画面或强制触发的测试素材替代。保留原图、原视频及版本、地图、角色、模式和战斗时间；如对应联动未自然出现，换一局录制。

| 场景 | 留下的证据 |
| --- | --- |
| 枯萎林地的陨石预警与引导 | 取包含落点圈、玩家移动和怪潮的截图。录像连续保留引导完成、落点锁定和陨石生效，不剪掉玩家撤离。 |
| 焦热荒原的火龙卷 | 保留熔岩、龙卷和身后火带同时可见的画面。录像展示玩家转向离开火带、魔物仍被卷入。 |
| 北境冰原的暴风雪与冰崩 | 截图保留风雪、冰崩倒计时和危险圈；录像展示撤离冰面或靠近篝火，不隐藏 HUD。 |
| 王之废墟的涨潮与连锁雷击 | 取涨潮淹过河湾外缘、链式雷网跨过水面的画面。用连续录像保留水位变化和落雷，可从中截取电弧出现的帧。普通落雷、冰雷共振和首领反伤电弧不作为水面连锁。 |
| 最终首领战 | 取首领、当前高亮分身和实际招式预警的画面，不公开结局演出和隐藏成就条件。 |

#### 手动录制的参考起点

按[固定种子单局启动](balance-playtest.md#手动启动单局)的方式手动进入标准局，并把地图、角色和种子替换为下表参数。该工具使用无永久强化的测试档。表中要求永久强化的镜头改用正常选图从已有生涯进入；该入口不能指定种子，应以场上可见的河湾和潮位为准。开始录制后正常游玩，保留战场与原生 HUD。这里的时间用于提前开始留意和录制；走位、升级和光照会改变画面，不保证复现相同事件。

| 场景 | 地图 / 角色 / 种子 | 录制起点 |
| --- | --- | --- |
| 引导陨石 | `woods` / `aisha` / `18437` | 从 2:30 的首灾提示开始留录；预警锁定前完成蓄力，圈出现后离开落点。 |
| 火龙卷 | `wastes` / `kane` / `24631` | 从约 16:55 靠近可见的熔岩池。17:00 锁定本轮龙卷位置后马上撤离；不要提前停在池边等怪围上来。确认龙卷着火且留下火带再取景。 |
| 暴风雪冰崩 | `frost` / `gareth` / `90221` | 3:00 前留在薄冰附近的干地观察首场暴雪；若未见到冰崩，可在 8:00 起留录下一次雪中机会。 |
| 废墟涨潮 | `king` / `nyssa` / `18437` | 1:25 在河岸开始留录，水线通常约 1:30 起推进。这段用于记录水位变化，不预期出现连锁雷击。 |
| 废墟涨潮与连锁雷击 | `king` / `nyssa` / 回放种子 `90221` | 用已升满永久强化的生涯档进入标准局。约 21:20 起靠近外围河湾，沿岸移动，注意躲开落点圈。优先保留 21:30–22:00 的连续录像；连锁只短暂出现，不必卡点截图。回放中的河湾位于出生区西北方向，中心地图坐标约 `(-37, -59)`。 |
| 最终首领 | `king` / `nyssa` / `18437` | 从 20:00 登场段开始。保留技能落点提示及随后高亮分身的画面；两者不在同一时刻时分别取镜。 |

核实时间：2026-11-25。0.2.296 固定输入回放中，林地陨石警示圈在 2:57 进入相机视锥，荒原仅调整走位靠近熔岩后，火龙卷与火带同在 17:02.03 进入视锥；冰原冰崩完整预警分别在约 8:10、16:20 进入视锥。废墟约 1:30 检测到涨潮岸边，约 20:52 检测到当前可击破分身及其高亮圈。[时间索引与种子](../builds/qa/capture-cues-0.2.296/summary.json)及[火龙卷走位日志](../builds/qa/capture-cues-0.2.296/lure/windows-pck/lure-kane-24631/run.log)。

核实时间：2026-11-25。0.2.298 的 macOS 试玩程序与在 macOS 加载的 Windows PCK 均在妮莎废墟标准局（种子 `90221`）的 21:36.05 检测到链式雷网。电弧两端在同一河湾，目标点只在涨潮时被淹，电弧的五个投影点均在视口内。该路线用正常操作走位、升级和引导，未强制生成天灾；同一组的 `18437` 对照未观察到该镜头。[回放与结算记录](../builds/qa/king-tide-capture-0.2.298/summary.json)。以上仅核对无界面场景状态，未打开窗口或采集素材；真实画面、可读性和商店素材验收仍需手动完成。

首条预告片建议先展示一段连贯的「预警 → 调整走位 → 天灾打中魔物」，再切换地貌、升级与首领战。预告片和截图待手动采集，胶囊待确认美术及商店名称。提交前还需填写发行方、定价、内容调查、系统需求及实际支持的语言和设备；没有对应验证的数据不填写为已支持。

本地预检约定：四张胶囊分别保存为 `capsules/header.png`、`capsules/small.png`、`capsules/main.png`、`capsules/vertical.png`，截图置于 `gameplay/`，预告片保存为 `trailer/gameplay.mp4`。可在填写 Steamworks 表单前运行：

```sh
python3 tools/check_steam_media.py /path/to/store-media
```

上面的轻量模式只检查 PNG 文件头、尺寸、截图数量与字节重复，以及预告片是否非空。提交前使用以下解码模式；用 Python 3.11 或更新版本在独立虚拟环境安装 [PyAV](https://pyav.basswood.io/docs/stable/api/container.html)。示例为 macOS shell，在 Windows 使用虚拟环境中的 `Scripts/python.exe`。

```sh
python3.11 -m venv .venv-steam-media
.venv-steam-media/bin/python -m pip install --only-binary=:all: 'av==18.1.1'
.venv-steam-media/bin/python tools/check_steam_media.py --decode /path/to/store-media
```

解码模式要求 PNG 以完整的 IEND 块结束，并能解码成单帧；即使像素能读取，缺少结束块的文件也不合格。解码像素完全相同的截图视为重复，即使压缩或元数据不同。MP4 先核对顶层数据块声明的长度是否超出文件实际范围，再完整解码视频和音轨。即使文件开头仍能播放，声明的数据块被截断也不合格。视频规格是本项目交付标准，不代表 Steam 只接受这些格式。自动预检不识别实录来源、近似重复、画面可读性、静音、音画同步或授权，也不代替 Steam 审核。

## 实测记录

核实时间：2026-11-25。当前候选版 0.2.299 的 Windows 预览与原始 ZIP 逐项一致，仍为本地占位模板。[只读核对](../builds/qa/ice-wall-local-motion-0.2.299/steam-verified.json)。完整 Python 回归启用解码依赖后 152 项通过；四张现有胶囊均可解码，预检仍拒收无实录截图和预告片的素材目录。[解码回归](../builds/qa/earned-upgrade-0.2.299/python-with-decode.log)及[素材预检](../builds/qa/earned-upgrade-0.2.299/store-media.json)。未启动 Steam 或上传。

核实时间：2026-11-25。将 0.2.298 的 Windows 预览目录与原始试玩 ZIP 逐文件比对，八个发布文件均一致，仍为占位模板。另在临时副本修改试玩说明并重新计算清单中的对应哈希：仅查目录与清单时通过，指定原始 ZIP 后拒绝。原版 ZIP、预览目录和清单均未改动；未启动 Steam 或上传。[比对报告](../builds/qa/steam-source-preview-0.2.298/source-tied.json)与[变更拒绝日志](../builds/qa/steam-source-preview-0.2.298/changed-with-source.log)。

核实时间：2026-11-25。0.2.298 的 Windows ZIP 本地预览清单、PCK 版本及八个发布文件通过只读核对。仍使用占位模板，未启动 Steam 或上传。[预检日志](../builds/qa/shake-combat-view-0.2.298/steam-preview.log)。

核实时间：2026-11-25。0.2.297 的 Windows 发布 ZIP 在本地生成了预览模板，八个文件与清单匹配，PCK 内嵌版本一致。只读预检返回 `template: true`、`preview_only: true`；未启动 Steam 或上传。[预检日志](../builds/qa/career-extension-schema-0.2.297/steam-preview.log)。

核实时间：2026-11-25。MP4 截断专项使用完整的 1080p H.264 / AAC 双轨合成文件，并将索引放在媒体数据之前。原样本正常解码；分别截去尾部 32 和 256 字节后，旧检查仍返回可解码的画面及音频，新检查均拒绝。8 项素材专项和 148 项 Python 测试通过；现有四张胶囊仍能解码，实录截图和预告片未提供，整套素材未通过。[专项日志](../builds/qa/steam-media-faststart-0.2.296/targeted.log)与[本地素材预检](../builds/qa/steam-media-faststart-0.2.296/local-store-media.json)。

核实时间：2026-11-25。只读核对 0.2.284 的现有 Windows 预览模板和八个发布文件均通过。临时副本额外加入文件或将 VDF 的 `Preview` 改为 0 时均被拒绝；还原副本后通过，原预览未修改。含 macOS 的双端路径使用合成夹具验证，不代表 macOS 已公证。日志位于 `builds/qa/steam-preview-preflight-0.2.284/`。

核实时间：2026-11-25。0.2.285 Windows 本地预览模板、PCK 内嵌版本及八个发布文件通过只读校验。由发布 ZIP 独立解压的文件均与预览清单匹配。预览仍使用占位 ID，未执行 Steam 安装、上传或发布。日志位于 `builds/qa/fresh-onboarding-0.2.285/`。

核实时间：2026-11-25。0.2.286 的 Windows 本地预览模板、PCK 内嵌版本及八个发布文件通过只读校验。由发布 ZIP 独立解压的文件均与预览清单匹配。预览仍使用占位 ID；未执行 Steam 安装、上传或发布。日志位于 `builds/qa/chain-steam-rim-0.2.286/`。

核实时间：2026-11-25。0.2.287 的 Windows 本地预览模板、PCK 内嵌版本和八个发布文件通过只读校验。仍使用占位 ID；未执行 Steam 安装、上传或发布。日志位于 `builds/qa/troll-heal-clock-0.2.287/`。

核实时间：2026-11-25。0.2.288 的 Windows 本地预览模板、PCK 内嵌版本和八个发布文件通过只读校验。仍使用占位 ID；未启动 Steam 或上传。日志位于 `builds/qa/elite-fire-first-tick-0.2.288/`。

核实时间：2026-11-25。四张简中胶囊通过 PNG 完整性和解码检查；未提供实际玩法截图和预告片，完整商店素材预检仍未通过。专项测试确认保留完整像素但缺少 IEND 的胶囊和截图都会被拒绝，损坏截图不计入最低数量。七项素材专项和 135 项 Python 测试通过，证据位于 `builds/qa/steam-media-png-integrity-0.2.281/`。

核实时间：2026-11-25。重新对 0.2.277 试玩 ZIP 生成离线 Windows 预览，模板和清单与现有预览逐字节一致。将解压的 macOS 测试副本中 PCK 换成 0.2.276、保留 0.2.277 的应用版本，预览脚本拒绝混装且未保留输出目录。未经改动的临时签名 macOS 包通过版本校验，但因没有公证票据被拒绝。12 项预览专项与 127 项 Python 测试通过。证据位于 `builds/qa/steam-macos-pck-version-0.2.277/`；未启动客户端、未上传。

核实时间：2026-11-22。0.1.61 的 Windows ZIP 已重新打包。标准 ZIP 解包校验通过，八个发布文件路径均为 ASCII，无 AppleDouble 或构建缓存；中文说明内容一致。SteamPipe 本地模板和文件校验清单已生成。使用 macOS 上的 Godot 4.5.1 对已分拣的 Windows PCK 检查了版本、关卡载入、移动、中文字体与资源。选择当前 macOS 临时签名包时，流程因未附公证票据而拒绝，并且没有留下预览目录。未运行 SteamCMD，未上传、未配置测试分支，Windows 原生运行未验收。

核实时间：2026-11-22。0.1.62 的 Windows 预览清单已重新生成，隔离加载的 PCK 版本、进度备用写入和主文件缺失回退均已验收。Windows 原生启动与 Steam 客户端更新仍待验证。

核实时间：2026-11-22。0.1.63 的 Windows 预览 PCK 在 macOS 上通过正文校验失败后的备用回退和 0.1.62 存档迁移测试。没有上传预览目录；Steam 客户端更新与 Windows 实机测试尚未执行。

核实时间：2026-11-22。0.1.64 的 Windows 预览 PCK 在 macOS 上通过独立启动和石像鬼俯冲预警专项检查；未执行 Steam 上传或 Windows 原生运行。

核实时间：2026-11-22。0.1.65 的 Windows 预览 PCK 在 macOS 上通过独立启动和外围祭坛交易专项检查；未执行 Steam 上传或 Windows 原生运行。

核实时间：2026-11-22。0.1.66 的 Windows 预览 PCK 在 macOS 上通过独立启动和洪水伤害专项检查；未执行 Steam 上传或 Windows 原生运行。

核实时间：2026-11-22。0.1.67 的 Windows 预览 PCK 在 macOS 上通过独立启动与基础天气专项检查；未执行 Steam 上传或 Windows 原生运行。

核实时间：2026-11-22。0.1.68 的 Windows 预览 PCK 在 macOS 上通过独立启动与弹幕命中专项。Windows 原生运行和 Steam 上传未执行。

核实时间：2026-11-22。0.1.69 的 Windows 预览 PCK 在 macOS 上通过独立启动与抗性精英专项。Windows 原生运行和 Steam 上传未执行。

核实时间：2026-11-22。0.1.70 的 Windows 预览 PCK 在 macOS 上通过独立启动、同帧复活和终局存档专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.71 的 Windows 预览 PCK 在 macOS 上通过独立启动和持续天灾边界专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.72 的 Windows 预览 PCK 在 macOS 上通过独立启动和石像鬼领主、风暴巨龙的预警专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.73 的 Windows 预览 PCK 在 macOS 上通过独立启动和荒原炎魔、瘟疫女巫的预警专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.74 的 Windows 预览 PCK 在 macOS 上通过独立启动、酸雨祭团导航与瘟疫女巫登场条件专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.75 的 Windows 预览 PCK 在 macOS 上通过独立启动和瘟疫女巫伏击落点专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.76 的 Windows 预览 PCK 在 macOS 上通过独立启动和有效升级选项专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.77 的 Windows 预览 PCK 在 macOS 上通过独立启动和首灾预告、引导锁定专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.78 的 Windows 预览 PCK 在 macOS 上通过独立启动和双侧装备面板专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.79 的 Windows 预览 PCK 在 macOS 上通过独立启动与气象罗盘专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.80 的 Windows 预览 PCK 在 macOS 上通过独立启动与局部酸雨范围专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.81 的 Windows 预览 PCK 在 macOS 上通过独立启动与精英出生抗性专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.82 的 Windows 预览 PCK 在 macOS 上通过独立启动与后期首领专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.83 的 Windows 预览 PCK 在 macOS 上通过独立启动与多首领入场专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.84 的 Windows 预览 PCK 在 macOS 上通过独立启动与预警音效播放位专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.85 的 Windows 预览 PCK 在 macOS 上通过独立启动与联动范围专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.86 的 Windows 预览 PCK 在 macOS 上通过独立启动与酸雨生效帧专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.87 的 Windows 预览 PCK 在 macOS 上通过独立启动与沙暴盲索敌专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.88 的 Windows 预览 PCK 在 macOS 上通过独立启动与冰崩预警专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.89 的 Windows 预览 PCK 在 macOS 上通过独立启动与雷电链索敌专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.1.90 的 Windows 预览 PCK 在 macOS 上通过独立启动与进化卸装专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.2.2 的 Windows 预览 PCK 在 macOS 上通过独立启动和雨天成就专项。未执行 Windows 原生运行或 Steam 上传。

核实时间：2026-11-22。0.2.2 的 Windows 原生验收工具已独立打包，未加入 SteamPipe 预览。预览重新生成并核对 Windows 试玩 ZIP 的 SHA-256，Windows PCK 在 macOS 上复核了版本和独立启动。验收工具的共用运行逻辑只在 macOS 解压包实测；没有 Windows 实机报告。

核实时间：2026-11-22。0.2.3 的 Windows 预览 PCK 在 macOS 上通过独立启动与薇尔残影专项。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.4 的 SteamPipe 预览由同版本的 Windows 试玩 ZIP 生成；预览 PCK 在 macOS 上通过角色与天象联动专项。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.5 的 Windows 预览 PCK 在 macOS 上通过敌人专项和独立资源包检查。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.6 的预览清单与 Windows 试玩 ZIP 的 SHA-256 一致；Windows 预览 PCK 在 macOS 上通过含召唤精英的敌人专项。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.7 的 Windows 预览 PCK 在 macOS 上通过区域首领专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.8 的 Windows 预览 PCK 在 macOS 上通过最终首领专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.9 的 Windows 预览 PCK 在 macOS 上通过敌人专项，预览清单与 Windows 试玩 ZIP 的 SHA-256 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.10 的 Windows 预览 PCK 在 macOS 上通过地图环境声资源和天气音轨切换专项，预览清单与 Windows 试玩 ZIP 的 SHA-256 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.11 的 Windows 预览 PCK 在 macOS 上通过移动天灾专项，预览清单与 Windows 试玩 ZIP 的 SHA-256 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.12 的 Windows 预览 PCK 在 macOS 上通过战利品显示和经验暂存专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.13 的 Windows 预览 PCK 在 macOS 上通过掉落物回收、经验暂存和磁力花专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.14 的 Windows 预览 PCK 在 macOS 上通过龙卷结束和「灾后余生」专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.15 的 Windows 预览 PCK 在 macOS 上通过地图配乐与环境声资源检查，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.16 的 Windows 预览 PCK 在 macOS 上通过地图和庇护篝火专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.17 的 Windows 预览 PCK 在 macOS 上通过敌人冲锋、石像鬼领主和天灾回归检查，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.18 的 Windows 预览 PCK 在 macOS 上通过冰原严寒、篝火和天灾界面专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.19 的 Windows 预览 PCK 在 macOS 上通过倒下原因、延迟弹幕归属与冰崩归属检查，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。Windows 原生运行及 Steam 上传尚未执行。

核实时间：2026-11-22。0.2.20 的 Windows 预览 PCK 在 macOS 上通过武器数值与进化卡片专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未验证 Windows 原生运行，也未上传 Steam。

核实时间：2026-11-22。0.2.21 的 Windows 预览 PCK 在 macOS 上通过地震裂缝与水域先后交叠的回归检查，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未验证 Windows 原生运行，也未上传 Steam。

核实时间：2026-11-22。0.2.22 的 Windows 预览 PCK 在 macOS 上通过首领转阶段与在途追踪弹回归检查，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未验证 Windows 原生运行，也未上传 Steam。

核实时间：2026-11-22。0.2.23 的 Windows 预览 PCK 在 macOS 上通过元素法术与首领保护目标回归，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未验证 Windows 原生运行，也未上传 Steam。

核实时间：2026-11-22。0.2.24 的 Windows 预览 PCK 在 macOS 上通过玩家弹幕满额和首领弹幕预留回归，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未验证 Windows 原生运行，也未上传 Steam。

核实时间：2026-11-22。0.2.25 的 Windows 预览 PCK 在 macOS 上通过损坏字段回退和 0.2.24 存档跨版本读写检查，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未执行 Windows 原生测试或 Steam 客户端更新。

核实时间：2026-11-22。0.2.26 的 Windows 预览 PCK 在 macOS 上通过商人窄缝选点专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未执行 Windows 原生测试、Steam 上传或客户端更新。

核实时间：2026-11-22。0.2.27 的 Windows 预览 PCK 在 macOS 上通过双首领攻击提示专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未执行 Windows 原生测试、Steam 上传或客户端更新。

核实时间：2026-11-22。0.2.28 的 Windows 预览 PCK 在 macOS 上通过经验宝石满额专项。预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致；未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.29 的 Windows 预览 PCK 在 macOS 上通过区块切换后的宝箱精英与掉落专项。预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致；未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.30 的 Windows 预览 PCK 在 macOS 上通过 500 怪物预算专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.31 的 Windows 预览 PCK 在 macOS 上通过双龙卷挣脱专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.32 的 Windows 预览 PCK 在 macOS 上通过自然、祭坛和狂暴雷暴重叠专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.33 的 Windows 预览 PCK 在 macOS 上通过冰原取暖与严寒同帧专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.34 的 Windows 预览 PCK 在 macOS 上通过庇护入圈、出圈和回血边界专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.35 的 Windows 预览 PCK 在 macOS 上通过深渊海啸专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.36 的 Windows 预览 PCK 在 macOS 上通过酸雨与火球同帧专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.37 的 Windows 预览 PCK 在 macOS 上通过多陨石碎冰专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.38 的 Windows 预览 PCK 在 macOS 上通过灾后余生与碎冰时序专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.39 的 Windows 预览 PCK 在 macOS 上通过火焰护甲精英火区专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.40 的 Windows 预览 PCK 在 macOS 上通过洪水同帧水线专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.41 的 Windows 预览 PCK 在 macOS 上通过法术水域到期专项，预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.42 的 Windows 预览 PCK 在 macOS 上通过薄冰落脚专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.43 的 Windows 预览 PCK 在 macOS 上通过跨区块冰崩专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.44 的 Windows 预览 PCK 在 macOS 上通过存档与成就专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-22。0.2.45 的 Windows 预览 PCK 在 macOS 上通过每日成绩专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.46 的 Windows 预览 PCK 在 macOS 上通过每日挑战换日专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.47 的 Windows 预览 PCK 在 macOS 上通过诅咒法球接触判定专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.48 的 Windows 预览 PCK 在 macOS 上通过雪女冰墙专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.49 的 Windows 预览 PCK 在 macOS 上通过敌方飞弹掩体专项；预览清单中的 SHA-256 与 Windows 试玩 ZIP 一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.50 的 Windows 预览 PCK 在 macOS 上通过每日挑战预览、焦点、跨日确认与结算专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.51 的 Windows 预览 PCK 在 macOS 上通过重叠龙卷、反方向输入和模拟左摇杆专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.52 的 Windows 预览 PCK 在 macOS 上通过重叠龙卷自然释放、甩飞碰撞和「灾后余生」专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.53 的 Windows 预览 PCK 在 macOS 上通过倒下时暂停拾取、复活后显示和选择升级及最终首领结算专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.54 的 Windows 预览 PCK 在 macOS 上通过「巨魔朋友」连续追随与存档复读专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.55 的 Windows 预览 PCK 在 macOS 上通过蒸汽与毒雾到期和雷电链跳跃专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.56 的 Windows 预览 PCK 在 macOS 上通过石像鬼俯冲与预警专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.57 的 Windows 预览 PCK 在 macOS 上通过厚墙内掉落可达性及奖励领取专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.58 的 Windows 预览 PCK 在 macOS 上通过酸雨蚀火伤害顺序及「灾后余生」专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.59 的 Windows 预览 PCK 在 macOS 上通过天灾和火球蒸汽归属、残留伤害以及「灾后余生」专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.60 的 Windows 预览 PCK 在 macOS 上通过暴雪篝火可达性专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.61 的 Windows 预览 PCK 在 macOS 上通过洪水与熔岩裂隙中的庇护篝火落点专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.62 的 Windows 预览 PCK 在 macOS 上通过「龙鳞」背击和成就复读专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.63 的 Windows 预览 PCK 在 macOS 上通过吸血精英实伤回血专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.64 的 Windows 预览 PCK 在 macOS 上通过经验宝石满额恢复专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.65 的 Windows 预览 PCK 在 macOS 上通过雷暴重叠、自然首雷预览和终局专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.66 的 Windows 预览 PCK 在 macOS 上通过「大地涌动」水域边界接触与天象联动专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.67 的 Windows 预览 PCK 在 macOS 上通过玩家飞弹掩体和最终首领专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.68 的 Windows 预览 PCK 在 macOS 上通过飞弹静态掩体、原生碰撞对照与动态冰墙回退专项；发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.69 的 Windows 预览 PCK 在 macOS 上通过庇护篝火可达性和水线更新专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.70 的 Windows 预览 PCK 在 macOS 上通过陨石余火到期的凯恩法伤及天灾余效专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及各分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.71 的 Windows 预览 PCK 在 macOS 上通过酸雨到期、重叠雨区和天灾余效专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.72 的 Windows 预览 PCK 在 macOS 上通过暴风雪起止帧、重叠降雪及雪女冰锥专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.73 的 Windows 预览 PCK 在 macOS 上通过陨石直击上限、地震巨像核心易伤及首领阶段专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.74 的 Windows 预览 PCK 在 macOS 上通过祭团与自然全场酸雨各自预警、生效的专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.75 的 Windows 预览 PCK 在 macOS 上通过火龙卷、火带和灾后余生专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.76 的 Windows 预览 PCK 在 macOS 上通过关窗进度复读与异常写入保护专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.77 的 Windows 预览 PCK 在 macOS 上通过终局天灾反伤、结算和深渊续战专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.78 的 Windows 预览 PCK 在 macOS 上通过终局法术、最后一击回血和深渊续战专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.79 的 Windows 预览 PCK 在 macOS 上通过自然天灾轮换和引导专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.80 的 Windows 预览 PCK 在 macOS 上通过火球撞墙落点、薄墙遮挡和蒸汽爆专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.81 的 Windows 预览 PCK 在 macOS 上通过绝对零度碎冰位移专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.82 的 Windows 预览 PCK 在 macOS 上通过首领及召唤物冻结专项，发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.83 的 Windows 预览 PCK 在 macOS 上通过熔岩与涨潮落脚点及熔岩反伤结算专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.84 的 Windows 预览 PCK 在 macOS 上通过深渊海啸撞墙、击退遮挡与水域专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.85 的 Windows 预览 PCK 在 macOS 上通过雷电链薄墙判定与两类雷系等距索敌专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.86 的 Windows 预览 PCK 在 macOS 上通过天灾反伤成就与结算后的控制、联动中止专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.87 的 Windows 预览 PCK 在 macOS 上通过洪水重叠及涉水计时专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机或 Steam 客户端测试。

核实时间：2026-11-23。0.2.88 的 Windows 预览 PCK 在 macOS 上通过键鼠和手柄提示切换、首灾引导、暂停、结算、重开和模拟断开专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.89 的 Windows 预览 PCK 在 macOS 上通过大厅返回焦点、成就领奖和永久成长购买专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.90 的 Windows 预览 PCK 在 macOS 上通过战斗成长、掉落道具与暂存经验专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.91 的 Windows 预览 PCK 在 macOS 上通过首领与精英掉落位置专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.92 的 Windows 预览 PCK 在 macOS 上通过未加载区块的掉落位置与四种地貌的障碍复现专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.93 的 Windows 预览 PCK 在 macOS 上通过首屏左摇杆导航与商店焦点专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.94 的 Windows 预览 PCK 在 macOS 上通过首领招式来源和延迟致命命中专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.95 的 Windows 预览 PCK 在 macOS 上通过四图地形流式加载、资源复用与外围掉落专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.96 的 Windows 预览 PCK 在 macOS 上通过外围祭坛资源复用与商人交易专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.97 的 Windows 预览 PCK 在 macOS 上通过龙卷复活、最终首领及角色专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.98 的 Windows 预览 PCK 在 macOS 上通过真结局按键隔离、翻页与保存专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.99 的 Windows 预览 PCK 在 macOS 上通过龙卷击败最终首领专项，覆盖标准局结算和深渊继续战斗。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.100 的 Windows 预览 PCK 在 macOS 上通过石化索敌、敌人行为、元素法术及空间索引专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.101 的 Windows 预览 PCK 在 macOS 上通过战斗赏金、最终首领与无限地图专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.102 的 Windows 预览 PCK 在 macOS 上通过首领分裂阵位、无限地图与掉落位置专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.103 的 Windows 预览 PCK 在 macOS 上通过雪女换位与冰原专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.104 的 Windows 预览 PCK 在 macOS 上通过首领援军及精英分裂阵位专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.105 的 Windows 预览 PCK 在 macOS 上通过四图卸载区块的援军阵位、掉落位置及首领专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.106 的 Windows 预览 PCK 在 macOS 上通过酸雨祭团阵位、敌人名额及移动天灾专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.107 的 Windows 预览 PCK 在 macOS 上通过酸雨调度、移动天灾与天灾预知专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.108 的 Windows 预览 PCK 在 macOS 上通过最终首领与龙卷风专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.109 的 Windows 预览 PCK 在 macOS 上通过雷暴复活、龙卷及最终首领专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.110 的 Windows 预览 PCK 在 macOS 上通过角色、雷暴复活和龙卷专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.111 的 Windows 预览 PCK 在 macOS 上通过区域首领、后段首领及天象联动专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.112 的 Windows 预览 PCK 在 macOS 上通过风暴巨龙、天灾预警及最终首领专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.113 的 Windows 预览 PCK 在 macOS 上通过石像鬼领主、天灾预警和后段首领专项。发布清单中的 SHA-256 与 Windows 试玩 ZIP 及八个分发文件一致。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.114 的 Windows 预览 PCK 在 macOS 上通过区域首领、天灾预警和最终首领专项。八个 Windows 安装文件通过发布清单核验。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.115 的 Windows 预览 PCK 在 macOS 上通过酸雨结算、移动天灾及后段首领专项。八个 Windows 安装文件通过发布清单核验。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.116 的 Windows 预览 PCK 在 macOS 上通过最终首领结算、天象联动及角色专项。八个 Windows 安装文件通过发布清单核验。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.117 的 Windows 预览 PCK 在 macOS 上通过冰崩、像素渲染和天灾预警专项。八个 Windows 安装文件通过发布清单核验。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.118 的 Windows 预览 PCK 在 macOS 上通过暴风雪交接、冰原取暖和天象联动专项。八个 Windows 安装文件通过发布清单核验。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.119 的 Windows 预览 PCK 在 macOS 上通过经验暂存、无限地图和成长专项。八个 Windows 安装文件通过发布清单核验。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.120 的 Windows 预览 PCK 在 macOS 上通过冰崩、天灾预警和像素渲染专项。八个 Windows 安装文件均匹配发布清单。未上传 Steam，未执行 Windows 实机、实际手柄或 Steam 客户端测试。

核实时间：2026-11-23。0.2.121 的八个 Windows 安装文件与发布清单匹配。预览 PCK 在 macOS 上通过天灾预警、天灾伤害、元素法术、最终首领与像素渲染专项；未在 Windows 实机运行，也未上传 Steam。

核实时间：2026-11-23。0.2.122 的八个 Windows 安装文件与发布清单匹配。预览 PCK 在 macOS 上通过最终首领、移动天灾、灾后回血及天象联动专项。未在 Windows 实机运行，也未上传 Steam。

核实时间：2026-11-23。0.2.123 的八个 Windows 安装文件与发布清单匹配。预览 PCK 在 macOS 无界面模式通过掉落暂存、掉落位置和局内经济专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.124 的八个 Windows 安装文件与发布清单匹配。预览 PCK 在 macOS 无界面模式通过陨石撤离满载对照、敌人、天灾和最终首领专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.125 的八个 Windows 安装文件与发布清单匹配。预览 PCK 在 macOS 无界面模式通过移动天灾、首领结算、灾后回血和成就专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.126 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过巨像抛岩、暴雪预警和最终首领结算专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.127 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过天灾预警、天灾伤害、最终首领和像素渲染专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.128 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过最终首领结算、天灾预警和天灾伤害专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.129 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过天灾预警、天灾伤害、天象联动和最终首领结算专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.130 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过天灾预警、龙卷与洪水、天象联动和最终首领结算专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.131 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过天象联动、天灾预警、灾后回血和最终首领结算专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.132 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过天灾预警、地貌、天象联动和区域首领专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.133 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过逆天之瞳、天灾预警、龙卷与洪水和像素渲染专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.134 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过逆天之瞳、天灾预警、天灾伤害和最终首领专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.135 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过天灾预警、中后期首领和最终首领专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.136 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过极速试炼、最终首领、选图输入和每日挑战专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.137 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过深渊结算、极速试炼、选图输入和每日挑战专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.138 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过四图地貌、天灾预警、像素渲染和冰原取暖专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.139 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过存档恢复、关窗进度和每日挑战专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.140 的八个 Windows 安装文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过存档失败后的导航、关窗重试和结算保留专项；未运行 Windows 实机或上传 Steam。

核实时间：2026-11-23。0.2.141 的八个 Windows 内容文件均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过首领奖励、角色解锁和复活进度的写入失败后补记专项。未运行 Windows 实机、Steam 安装更新或上传。

核实时间：2026-11-23。0.2.142 的八个 Windows 内容文件和源 ZIP 均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过奥术风暴接触命中专项及四图 12 局标准回放。未运行 Windows 实机、Steam 安装更新或上传。

核实时间：2026-11-23。0.2.143 的八个 Windows 内容文件和源 ZIP 均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过巨魔回血节奏专项。未运行 Windows 实机、Steam 安装更新或上传。

核实时间：2026-11-23。0.2.144 的八个 Windows 内容文件与源 ZIP 均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过静态掩体、动态冰墙及元素法术回归。未运行 Windows 实机、Steam 安装更新或上传。

核实时间：2026-11-23。0.2.145 的八个 Windows 内容文件与源 ZIP 均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过复活与连续成就的专项检查。未运行 Windows 实机、Steam 安装更新或上传。

核实时间：2026-11-23。0.2.146 的八个 Windows 内容文件与源 ZIP 均与发布清单匹配。预览 PCK 在 macOS 无界面模式通过倒下到离场之间的结算专项。未运行 Windows 实机、Steam 安装更新或上传。
