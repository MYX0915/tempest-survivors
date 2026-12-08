# Steam 简中胶囊

这些 SVG 是《天灾幸存者》的商店封面草稿。每张 SVG 均包含独立构图、矢量标题和角色精灵，修改不依赖已安装的字体。主视觉取自游戏内角色，但不作为真实玩法画面或视频。

| 文件 | 交付像素 |
| --- | --- |
| `header.svg` | 920×430 |
| `small.svg` | 462×174 |
| `main.svg` | 1232×706 |
| `vertical.svg` | 748×896 |

从项目根目录运行以下命令，把原尺寸 PNG 写入本地商店素材目录。已有同名 PNG 时会被覆盖；该命令不启动游戏、编辑器或 Steam。

```sh
output=builds/Steam-Store-Media-0.2.218
mkdir -p "$output/capsules"
for name in header small main vertical; do
  rsvg-convert "docs/steam-media/$name.svg" -o "$output/capsules/$name.png" || exit 1
done
python3 tools/check_steam_media.py "$output"
```

验收以本地预检、人工美术复核和最终 Steam 审核为准。仅有胶囊时，预检仍会报缺少真实玩法截图和预告片；不要将胶囊复制为截图来满足数量条件。

## 附录：素材来源

法师、骷髅、哥布林和石像鬼取自本项目的 `assets/actors/`；标题轮廓使用项目内的 Noto Sans CJK SC，参见[字体许可](../../assets/fonts/licenses/NotoSansCJK-OFL.txt)。
