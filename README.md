# Balance Maze · 迷宫走珠

<p align="center">
  <img src="doc/img/poster.jpg" width="300" alt="Balance Maze — tilt into a little adventure">
</p>

<p align="center">
  <a href="https://apps.apple.com/app/id6826287974"><img src="doc/img/appstore-badge.svg" alt="Download on the App Store" height="60" /></a>
</p>

<p align="center">
  🎮 Now live on the App Store (free) — search <b>“Starroll Maze” / “Balance Maze”</b> to play on iPhone and iPad.<br>
  现已上架 App Store（免费），搜索 <b>「迷宫走珠」</b> 即可下载游玩。
</p>

## About (English)

**Balance Maze（迷宫走珠）** is a native iPhone / iPad tilt-marble game for practicing spatial awareness and hand-eye coordination. Hold your phone with both hands, tilt gently, and roll the marble through the maze to the star — or drag it directly on the board. There is no timer to beat you and no lives to lose: just balance, momentum and one clean route.

- **12 hand-illustrated levels** across six themes — Animal Town, Candy Land, Forest, Ocean, Cloud Castle and Space — plus endless random mazes in three difficulties.
- **Real toy-counter feel**: springs, one-way portals, gates with keys, tunnels, slopes, ice, mud, conveyor strips, whirlpools and crumbling cloud bridges, each theme with its own mix.
- **Tilt control you can tune** (0.5–2.5×), with level calibration; original piano soundtrack and gentle haptics, all optional.
- **Private by design**: no accounts, no ads, no network requests, no data collection. iOS / iPadOS 17+, Swift + SpriteKit, zero third-party dependencies.

| Menu | Gameplay | Adventure Map |
| :---: | :---: | :---: |
| <img src="doc/img/01-menu.png" width="200" alt="Main menu"> | <img src="doc/img/02-easy-gameplay.png" width="200" alt="Gameplay"> | <img src="doc/img/03-levels.png" width="200" alt="Level select"> |

## 中文简介

**迷宫走珠（Balance Maze）** 是一款面向空间感知与手眼协调练习的原生 iPhone / iPad 倾斜走珠迷宫游戏。双手握持设备，轻轻倾斜让滚珠穿过迷宫抵达星星终点，也可以直接在盘面上按住拖动。没有倒计时压力、没有生命值惩罚，只有平衡、惯性和一条属于你的路线。

- **12 个手绘插画关卡**，六大主题：动物小镇、糖果乐园、森林探险、海底世界、云朵城堡、太空乐园；另有三种难度的无限随机迷宫。
- **真实玩具盘面手感**：弹簧、单向传送门、钥匙开关门、隧道、坡道、冰面、泥地、加速带、漩涡、会塌的云桥，每个主题有自己的机关组合。
- **可调倾斜灵敏度**（0.5–2.5×）与水平校准；原创钢琴配乐和柔和震动反馈，均可关闭。
- **注重隐私**：无账号、无广告、无网络请求、不采集数据。iOS / iPadOS 17 起，Swift + SpriteKit，无第三方依赖。

以下为开发与技术文档（中文）。

---

## 运行

1. 用 Xcode 打开 `BalanceMaze.xcodeproj`，选择 `BalanceMaze` scheme。
2. 在 Signing & Capabilities 选择自己的开发团队，并使用自己的 Bundle Identifier；连接 iPhone 或 iPad 真机运行。
3. 双手舒适握持后点击「校准水平」，轻轻倾斜设备，也可以在迷宫上按住并拖动控制滚珠。

倾斜输入来自 Core Motion 的 `deviceMotion.gravity`（系统融合加速度计与陀螺仪）。SpriteKit 负责重力、碰撞和阻尼；单纯平移设备不会持续推动珠子。iPhone 使用竖屏，iPad 支持横竖屏和窗口缩放。

## 已实现

- 默认全屏游玩：俯视 2.5D 玩具盘、圆润不透明隔板、带高光与接触阴影的彩色滚珠和星星终点，保留关卡、计时、最佳成绩与底部操作。
- 六个主题：动物小镇、糖果乐园、森林探险、海底世界、云朵城堡、太空乐园。12 个固定关卡各有独立插画，显示在选关卡片、关卡按钮和独立棋盘底图节点中；随机关卡从所选主题的两张插画中按种子选择。每个固定关卡有独立墙面样式，共 12 种；六个主题各有 GPT Image 滚珠精灵。
- 12 个固定关卡，规模从 6×10 到 13×20；各关最佳成绩独立保存。新版地图使用新成绩分区，不覆盖旧成绩。
- 随机探险岛：轻松 7×11、进阶 10×16、挑战 13×21。新种子生成新地图；「重来」保留当前地图，过关后可生成下一张。
- 暂停 / 继续、重新开始、水平校准、短暂路线提示。切后台和弹窗时停止计时与传感器更新。
- 倾斜灵敏度默认 1.6×，可调 0.5–2.5×；旧版本用户首次升级迁移到 1.6×，之后尊重已保存的选择。
- 原创钢琴背景音乐、柔和碰撞 / 过关音效和震动默认开启，可在设置中分别关闭并记忆选择。
- 进阶关卡在正确路线最长的直道上放一条 2–3 格的隧道，隧道内没有岔路，小球只能从另一头出来；隧道内摩擦降低，进出洞口有震动和出口涟漪。2.5D 坡道的下坡力约为最小满倾斜的七成，在坡口平滑过渡，顺坡明显加速、逆坡要用力倾斜；坡上小球随高度略微放大，阴影偏向下坡侧。
- 每个主题有自己的机关组合，沿正确路线均匀放置，每关最多 4 个、弹簧最多 1 个：动物（加速带、弹簧、泥地 + 开关门）、糖果（弹簧、泥地、加速带 + 传送门）、森林（泥地、弹簧、加速带 + 开关门）、海洋（洋流顺逆交替、弹簧、加速带 + 传送门）、云朵（冰面、弹簧、加速带 + 开关门）、太空（加速带、冰面 + 传送门，整体滚动阻力更低）。弹簧让小球沿走廊跳起约 1.6 格，跳跃不穿墙，碰撞体半径始终不变。
- 开关门挡住路线中段的一条通道，钥匙开关放在门关着时也能到达的支路尽头（或门前的路线上），测试会验证 12 关和随机地图都能通过；横竖屏切换保留开门状态。传送门是单向的，从路线前段的紫色入口送到更靠前的出口，不跳过开关门。入口只放在没有岔路的走廊格，出口一定在入口之后、门之前。弹簧和加速带只在顺着方向进入时触发，倒着滚过去不会被弹回，所以不会把钥匙或收藏物隔在单向机关后面。漩涡 / 黑洞旁边的路线格不放坡道、机关和传送门，吸力不会和其它力叠加超过最小满倾斜。
- 每个主题另有专属元素：动物小镇的栅栏按 3.6 秒节奏开合（开 2 秒，关闭前变亮提示，小球在门口时不会关上）；糖果乐园有一面可撞碎的糖果墙，用力撞 3 次碎开，选在能把路线缩短至少 4 格的位置，撞它不计碰墙；森林的直道上有贴墙小坑，另一半走廊是安全通道，掉进去回到最近经过的旗子（起点也算）；海底和太空在路线旁的死胡同里放漩涡 / 黑洞，靠近时把小球往里吸；云朵城堡有逆风风扇（风力低于最小满倾斜，能顶过去）和云桥，停留超过 1.2 秒会塌，小球退回桥前一格。
- 撞墙时小球朝墙面方向挤压回弹，墙面闪一下并飞出几粒碎屑；碰撞冲量大于 0.15 且间隔 0.5 秒以上才计入碰墙次数，贴墙滑行不计。
- 不设倒计时、生命值或失败惩罚。滚珠碰到终点光圈立即通关，无需停留或保持平衡，播放星星散开动画；开启系统“减少动态效果”时降低动画。
- iPad 横竖屏适配：转置同一迷宫、映射小球位置和速度，保持进度。
- 无账号、广告、网络请求或数据采集。

## 随机迷宫算法

`Maze.swift` 使用带种子的生成树算法。前期关卡和轻松随机地图保留随机深度优先搜索；第 4 关起以及进阶、挑战随机地图使用 growing-tree 变体，在最近活动格子和随机活动格子之间选择，生成更多分支。固定比较原始布局和 24 个候选，按通关路线上的选择点、总岔路数及足够的路径长度评分，避免只有一条长走廊。候选数固定，总复杂度仍为 O(格子数)。

生成机关后，`MazeFeatures.solvable` 在（格子，门是否已开）状态图上做穷举搜索：终点和收藏物都能到达，且小球能到达的任何状态都还能走到终点，不会被单向传送门或门困住；可撞碎的糖果墙按撞开和不撞两种情况都验证。万一不满足，就去掉传送门或开关门，而不是生成一张无法通关的地图。回归测试覆盖 12 关和 6 主题 × 3 难度 × 60 个种子共 1092 张地图。

每个格子都能到达，任意两个格子之间有唯一通路；相同尺寸、模式和种子可以复现地图。BFS 从滚珠所在格子计算提示路线，无需联网。新版布局使用 v4 成绩键，旧记录保留。32 个 10×16 种子的回归检查中，岔路总数由 507 增至 940，通关路线上的选择点由 185 增至 564；这些是该测试集的统计，并非每张地图的固定数值。

## 主题插画

通过内置 GPT Image 工具分别生成主题插画、第二关插画、滚珠精灵和 App Icon。插画与精灵保留透明背景；图标按 iOS 规范打包成 1024×1024 不透明 PNG。所有图片保存在 `BalanceMaze/Assets.xcassets/`，无需运行时请求图片服务。

- 原有六张插画：`Theme{Animals,Candy,Forest,Ocean,Clouds,Space}.imageset/`。
- 新增第二关插画：`Level{Animals,Candy,Forest,Ocean,Clouds,Space}2.imageset/`。
- 六种滚珠：`Ball{Animals,Candy,Forest,Ocean,Clouds,Space}.imageset/`。
- 天空城堡专属插画：`LevelSkyCastle.imageset/LevelSkyCastle.png`；第 9 关「云朵阶梯」明确绑定彩虹云梯/热气球图，第 10 关「天空城堡」明确绑定蓝顶浮岛城堡图。固定关卡在 `MazeLevel.all` 中逐关指定资源，不再按主题奇偶推断。棋盘插画使用独立的 `levelArtwork` 精灵节点，透明度 28%，不再以 13% 透明度合入底板；切关重建节点，转屏保留该关资源。
- 应用图标：`AppIcon.appiconset/AppIcon.png`。

墙面由原生绘图绘制材质，裁剪在真实隔板范围内，不增加碰撞体。墙面样式由关卡的 `wallStyle` 独立指定，传入场景并在转屏时保留，不再仅依赖主题。12 关分别为：橡木、胡萝卜菜园、棉花糖软块、焦糖布丁、斑点蘑菇、藤蔓树篱、珊瑚、扇贝、云团、城堡砌块、月球舱板、银河星纹。随机地图按主题和种子选择该主题下的两种墙面。滚珠按透明轮廓统一到 104/128 显示直径，对应原有物理半径；纹理按主题缓存。滚珠表面通过球面着色器按实际位移/物理半径计算四元数旋转，图案随前后左右移动绕球面滚动，光照、高光和边缘反射保持固定；停止移动即停止旋转，重开关卡复位，iPad 转屏保留旋转朝向。碰撞仍由原有的稳定 2D 圆形物理体处理。

公共提示词：Production square transparent children's 2.5D marble maze theme vignette, premium soft clay/handpainted toy, rounded friendly forms, upper-left soft studio light/contact shadows, three-quarter overhead, 85% fill with transparent padding. No text/logos/UI/frames/maze walls/marbles/collectible balls, no copyrighted characters.

各主题提示词的主体与配色：
- Animals：caramel bear, cream rabbit, peach roof cottage, rounded tree, flowers; apricot/cream/coral/sage.
- Candy：frosting-roof candy house, spiral lollipop, macarons, donut/leaves; rose/lilac/vanilla/mint.
- Forest：gentle fox, spotted mushrooms, mossy stump, ferns/tree; sage/moss/orange/cream.
- Ocean：turquoise whale, turtle, coral, seaweed/shell/sand; aqua/coral/cream, no bead-like bubbles/pearls.
- Clouds：lavender/ivory castle, peach flags, pillowy clouds, short rainbow, golden stars.
- Space：cream/coral rocket on lilac moon, ringed planet, stars; periwinkle/lavender/gold/coral.

新增插画的公共提示词：Use case: stylized-concept. Asset type: children's marble maze level illustration, square transparent vignette. Premium rounded soft clay toy and handpainted finish, three-quarter overhead composition, upper-left studio light, gentle contact shadows. Main silhouette centered, 85% fill with transparent padding. No text, logos, UI, frames, maze walls, loose marbles, copyrighted characters. Clearly readable at thumbnail size.

| 主题 | 第二张插画主体 | 墙面材质 | 滚珠主体 |
| --- | --- | --- | --- |
| 动物小镇 | 奶油色小兔、木桥、胡萝卜花园和风车 | 橡木纹与木节 | 湖蓝玻璃与奶油色爪印 |
| 糖果乐园 | 樱桃布丁山、糖果旋转木马和威化台阶 | 粉红糖霜与奶油斜纹 | 粉色糖果玻璃与奶油旋纹 |
| 森林探险 | 红松鼠、苔藓宝箱、蕨叶和空心树桩 | 绿色树篱与藤蔓叶纹 | 琥珀玻璃与绿叶 |
| 海底世界 | 桃色章鱼、珊瑚拱门、海草和扇贝宝箱 | 珊瑚弧纹与浅色孔点 | 珊瑚橙玻璃与青色贝壳 |
| 云朵城堡 | 象牙色热气球、云团、彩虹桥和金色星星 | 薰衣草色底与象牙白云团 | 淡紫玻璃与云朵、金色月牙 |
| 太空乐园 | 月球车、蓝色陨石坑、天文台和卫星天线 | 舱板接缝与薄荷色灯带 | 深蓝紫玻璃与金色星星 |

天空城堡专属图使用内置 GPT Image 生成，提示词：A distinctive sky-blue and warm ivory toy castle with three round blue-roof towers on a floating grassy island, golden pennants, a short wooden drawbridge and a small waterfall spilling into fluffy clouds below. A small friendly white bird perched on the central tower. Different composition from the lavender cloud castle: blue cone roofs, asymmetrical three towers, green floating island, drawbridge, warm golden details. Premium rounded soft clay toy, handpainted finish, three-quarter overhead, upper-left studio light, centered 85% fill with transparent padding. No text, logos, UI, frames, maze walls, marbles, hot air balloons or copyrighted characters. Readable at thumbnail size.

滚珠公共提示词：Use case: stylized-concept. Asset type: single game rolling marble sprite on genuine transparent background. Exactly one themed glass sphere (subject as above). Perfect circular silhouette occupying 80% of square canvas, centered at 50% 50%, equal clear padding. Top-down orthographic view of a sphere, premium polished toy glass, light reflection upper left, subtly darker lower-right rim. Strong large simple motif readable at 24px. No pedestal, external cast shadow, rings outside sphere, ears, protrusions, text, logos or other objects.

图标提示词：Use case: stylized-concept. Asset type: iOS App Store icon for a children's tilt marble maze game named 迷宫走珠, no typography. Square full-bleed opaque warm ivory background with soft peach to pale mint gradient. A beautifully made top-down rounded coral and lavender toy maze, simple clear 3-turn path, one shiny turquoise glass marble prominent at lower left, small golden star at upper right goal. Premium playful soft 2.5D toy aesthetic, upper-left studio lighting, generous bold forms legible at 60px, central composition with safe 10% margin. Artwork fills square, no rounded outer icon mask, no outer frame, no transparency, no black background, no text/logos/watermark. Deliver exactly 1024x1024 pixels.

## 原创钢琴配乐

`BalanceMaze/Audio/BubbleSteps.wav` 是本项目合成的约 34 秒轻快钢琴曲《Bubble Steps》，旋律采用公版传统曲调 Frère Jacques（中文常称《两只老虎》），并重新编配了伴奏；不含歌词，也没有使用第三方录音、采样、MIDI 或商业改编曲谱。编配和合成程序保存在 `Tools/generate_music.py`，可随本项目 App 使用、修改和分发。

运行 `python3 Tools/generate_music.py` 可重新合成，并检查非静音、无削波和循环边界。播放使用 AVAudioPlayer，跟随设备静音模式；暂停、过关、切后台时暂停音乐，设置弹窗内继续播放，方便试听开关。处理音频中断及耳机断开，不开启后台音频。

## 核心验证

```sh
swiftc -module-cache-path /tmp/migong-module-cache BalanceMaze/Maze.swift Tests/MazeTests.swift -o /tmp/migong-tests
/tmp/migong-tests
swiftc -module-cache-path /tmp/migong-module-cache BalanceMaze/Maze.swift BalanceMaze/MazeLevel.swift BalanceMaze/MazeTheme.swift Tests/IterationTests.swift -o /tmp/migong-iteration-tests
/tmp/migong-iteration-tests
swiftc -module-cache-path /tmp/migong-module-cache BalanceMaze/Maze.swift BalanceMaze/MazeLevel.swift BalanceMaze/MazeTheme.swift Tests/ThemeTests.swift -o /tmp/migong-theme-tests
/tmp/migong-theme-tests
swiftc -module-cache-path /tmp/migong-module-cache BalanceMaze/Maze.swift Tests/BranchingTests.swift -o /tmp/migong-branch-tests
/tmp/migong-branch-tests
swiftc -module-cache-path /tmp/migong-module-cache BalanceMaze/Maze.swift BalanceMaze/MazeLevel.swift BalanceMaze/MazeTheme.swift Tests/PlayRulesTests.swift -o /tmp/migong-play-tests
/tmp/migong-play-tests
swiftc -module-cache-path /tmp/migong-module-cache BalanceMaze/Maze.swift BalanceMaze/MazeLevel.swift BalanceMaze/MazeTheme.swift Tests/AssetTests.swift -o /tmp/migong-asset-tests
/tmp/migong-asset-tests
swiftc -module-cache-path /tmp/migong-module-cache BalanceMaze/Maze.swift BalanceMaze/MazeLevel.swift BalanceMaze/MazeTheme.swift Tests/MarbleRollTests.swift -o /tmp/migong-roll-tests
/tmp/migong-roll-tests
```

覆盖 320 个迷宫的完整连通性、双向通路、闭合外边界、无环性、提示路径、种子复现、横竖屏转置后的通路一致性；另验证 12 个关卡、随机地图与主题成绩隔离、默认设置、旧灵敏度迁移，以及机关避开起终点与岔路。素材检查验证应用名称、图标不是黑图且符合尺寸/不透明要求、12 张关卡插画互不相同，以及六种滚珠精灵存在并带透明背景。

`swift -module-cache-path /tmp/migong-module-cache Tests/MarbleShaderChecks.swift` 可在有 Metal 的 Mac 上离屏渲染三个球面朝向，确认着色器能运行且图案随朝向变化；预览输出到 `/tmp/migong-roll-{0,1,2}.png`，不启动模拟器或打开窗口。

`python3 Tests/run_physics_checks.py` 默认只编译 SpriteKit 场景检查，不启动模拟器；此检查不等同于实际碰撞或手感验收。

`python3 Tests/run_motion_checks.py` 在 Mac 上执行实际重力转换代码，覆盖四种界面朝向的 16 个倾斜方向用例，防止横屏控制反向。

运动方向、校准舒适度、滚动手感、音乐听感与触感反馈需要在真机确认。本轮只做编译与不依赖模拟器的核心检查，未运行模拟器。游戏已上架 App Store（免费，分类：教育）：<https://apps.apple.com/app/id6826287974>，可搜索「迷宫走珠」下载游玩；当前商店英文名仍为 Starroll Maze，App 内显示名为迷宫走珠。

## 探索与星级

每局通关基础分 1000，主题收藏物 +300，时间奖励 0–500；有效碰墙每次扣 20，最多扣 400。碰撞冲量大于 0.15 才计数，0.5 秒内连续碰撞合并；提示不扣分。最快时间、最高分、最高星级分别保存。

一星：到达终点；二星：另需领取收藏物；三星：再满足本关时间及碰墙上限。游戏顶部显示目标，结算显示实际结果。收藏物优先放在不经过终点即可抵达的支路尽头；没有合适支路时放在起点至终点的路线中段，避免自动通关后无法领取。「棉花糖小径」已启用支路，其旧版最快时间与新地图隔离。

关卡按顺序解锁：上一关至少 1 星才能玩下一关，第一关和随机探险岛始终开放。通关结算可「分享成绩」，分享内容为成绩卡图片加一句文字。

三星时间按经过收藏物的完整路线长度乘以逐关配置的每格时间再加 15 秒计算，最低 45 秒；碰墙上限为路线格数除以 4，最低 8 次。这是初始调参值，仍需真机校准。隧道顶棚遮挡滚珠，地下位置用小标记提示，坡道、弹簧、洋流等力度为初始调参值，需真机校准。入门第一关不放坡道、隧道或机关。

启动后先显示主菜单，可开始游戏、选关、查看玩法或调整设置。每次开局、重来和下一关先显示 Ready · 3、2、1 · Go!，倒计时结束后才启用滚珠控制与计时；切后台或打开弹窗会暂停倒计时。暂停页和结算页可返回主菜单，再次开始会重置当前关卡。
