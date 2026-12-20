# 当前游戏素材

每个角色在 `Humans/<角色>/` 或 `Monsters/<魔物>/` 有一个目录，包含图片、动作帧、sprite_frames.tres、animated_sprite.tscn 和附属特效。

- 早期多帧横向图集：保留已有色彩与原始显示精度。
- 后期独立姿势帧：使用 C 方案二倍精度，直接使用未加滤镜的原色版本。源 PNG 保持完整画布，编辑器插件 `addons/trimmed_pose/` 在导入时裁切透明留白并记录原画布与裁切偏移以降低运行显存占用。
- 对应 SpriteFrames / 独立角色场景：`assets/characters/`。
- 旧原图与 V1/V2/V3 历史版本：`archive/character_assets_20261026/`，不会导入或打包。

素材精度由图录与 SpriteFrames 元数据记录。高精度角色的像素密度为 2，显示时自动归一化，体型与脚底位置不会翻倍。

图鉴缩略图引用原待机帧。更新角色动画后，运行 `Godot --headless --path . --script tools/sprite_cleanup/build_idle_previews.gd` 刷新预览索引。追加 `-- --check` 可核对帧引用与显示尺寸。
