# SnapPlain · 截图与纯文本工具

**简体中文** | [English](README.en.md)

![平台 macOS 14+](https://img.shields.io/badge/platform-macOS%2014%2B-lightgrey)
![Swift](https://img.shields.io/badge/Swift-6-orange)
![零第三方依赖](https://img.shields.io/badge/dependencies-none-brightgreen)
![不联网](https://img.shields.io/badge/network-none-blue)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)

> 按 `⌥⇧S` 框选截图，可直接用画笔涂画标注后复制保存；按 `⌥⇧O` 框选识别图片里的文字；按 `⌥⇧V` 把剪贴板里的富文本剥成纯文本并直接粘贴到当前应用。一个菜单栏小工具，安装包 2 MB 出头。

![SnapPlain 图标](https://cdn.jsdelivr.net/gh/isnotry/SnapPlain@main/docs/icon.png)

---

## 它是什么

SnapPlain 是一个 macOS 菜单栏常驻小工具，只做三件高频小事：

1. **框选截图 + 画笔标注** —— 全局快捷键呼出，屏幕冻结后拖一个框，松手进入画笔标注模式：可在选区内自由涂画、切换颜色和粗细、撤销/清空，还可以用面板上的取色器吸取屏幕上任意位置的颜色（复制 `#RRGGBB`）；点选区下方浮出的微信风格图标面板「完成」按钮（或按 `Enter`）把带标注的截图写进剪贴板（可选同时存盘）。
2. **文字识别** —— 按 `⌥⇧O` 框选屏幕上任意区域（图片、视频、扫描件、截图都行），用系统 Vision 框架本地识别中英文文字，直接复制到剪贴板。
3. **粘贴为纯文本** —— 从网页、Word、微信里复制出来带样式、带零宽字符、带一堆空行的文字，按一下 `⌥⇧V`，洗成纯文本并直接贴进当前应用，不用再手动 `⌘V`。

技术栈是纯原生 Swift（ScreenCaptureKit + Vision + AppKit + Carbon 热键），**没有任何第三方依赖**，不用 Electron、不用 WebView，不联网、无账号、无遥测。

## 特性

- **全局热键** —— `⌥⇧S` 截图、`⌥⇧O` 文字识别、`⌥⇧V` 粘贴为纯文本，在哪个 App 里都能按，三个热键都能在设置里自定义
- **设置窗口** —— 自定义快捷键、切换界面语言（跟随系统 / 简体中文 / English）、更改截图保存文件夹
- **多屏 + Retina** —— 每块屏幕盖一层遮罩，按像素倍率精确裁剪，选区角标实时显示像素尺寸
- **拖框 + 画笔标注（微信截图风格图标面板）** —— 松手后在选区内直接拖动鼠标涂画；选区下方浮出圆角图标面板（浅色白底 / 深色自动跟随系统，强调色取 App 图标的蓝色系）：画笔、取色器、6 种颜色、3 档粗细、撤销、清空、取消、蓝色「完成」按钮，全部点面板操作，不需要记快捷键；也支持 `Enter` / `⌘C` 完成、`⌘Z` / `Delete` 撤销、`Esc` 取消，合成后的图写入剪贴板（PNG + TIFF）
- **取色器** —— 点画笔右边的滴管按钮进入取色模式：光标移到哪里，旁边就浮出圆形像素放大镜、当前颜色色块和十六进制色值（如 `#FFFFFF`）；点一下把色值（大写 `#RRGGBB`）复制到剪贴板，同时自动回到画笔。取色范围是整张冻结屏幕画面，不限选区，也不受压暗遮罩影响
- **简易文字 OCR** —— `⌥⇧O` 框选后本地识别中英文，按行从上到下排序、自动清理后复制到剪贴板（不联网）
- **一键粘贴为纯文本** —— 清洗剪贴板后自动模拟 `⌘V` 贴进当前光标处（需辅助功能权限）
- **文本清洗** —— 统一换行、去零宽字符、不换行空格归普通空格、每行去首尾空白、连续空行合并
- **可选自动存盘** —— 菜单里一键开关，存到 `~/Pictures/SnapPlain/Snap-YYYY-MM-DD-HHmmss.png`
- **登录时启动** —— 走系统 `SMAppService`，不需要额外守护进程
- **轻** —— 安装包 ~2.3 MB，常驻内存几十 MB，空闲时不轮询、不耗电

## 快捷键

| 按键 | 效果 |
|---|---|
| `⌥⇧S`（全局） | 框选截图：拖出选区 → 在下方图标面板选颜色/粗细涂画，或点滴管取色复制色值 → 点「完成」复制到剪贴板 |
| `⌘Z` / `Delete` | 可选：撤销上一笔（也可点面板撤销图标） |
| `Esc` | 取消当前截图或标注（也可点面板 ×） |
| `⌥⇧O`（全局） | 框选文字识别：拖出选区 → 本地 OCR → 识别结果复制到剪贴板（自己再 `⌘V`） |
| `⌥⇧V`（全局） | 把剪贴板里的富文本剥成纯文本，并直接粘贴到当前应用（自己先 `⌘C` 复制好） |

## 文本净化规则

`⌥⇧V` 会做这些事，然后只往剪贴板里留一种纯文本类型，再模拟一次 `⌘V` 贴出去：

- `\r\n` / `\r` 统一成 `\n`
- 去掉零宽字符 `U+200B / 200C / 200D / FEFF / 2060`
- 不换行空格 `U+00A0` 等 → 普通空格
- 每行去掉首尾空白
- 连续空行合并成一个空行，去掉首尾空行

## 设置

菜单栏图标 →「设置…」（或应用已在运行时再次打开 SnapPlain）可以调整：

- **快捷键**：截图 / 文字识别 / 粘贴为纯文本三个全局热键，点击输入框后按下新组合即可修改（必须带 `⌃` / `⌥` / `⌘` 之一，`Esc` 取消），每一行都可一键重置默认；重复或被其他应用占用会提示并回滚。
- **截图**：截图后是否自动存盘、保存文件夹（「更改…」选择任意目录、「打开」直达 Finder、「恢复默认保存位置」回到 `~/Pictures/SnapPlain`）。
- **通用**：界面语言（跟随系统 / 简体中文 / English），以及登录时启动开关。

## 安装与使用

从 [Releases](https://github.com/isnotry/SnapPlain/releases) 下载 `SnapPlain-x.y.z.zip`，解压把 `SnapPlain.app` 拖进「应用程序」。

未做 Apple 开发者签名，首次打开需右键 App → 打开（或在「系统设置 → 隐私与安全性」里点「仍要打开」）。

首次截图或文字识别时 macOS 会要求**屏幕录制**权限：到「系统设置 → 隐私与安全性 → 屏幕录制」勾选 SnapPlain；如果授权后仍无法截图，退出应用重新打开一次即可。

### 从源码构建

需要 macOS 14+ 与 Xcode Command Line Tools（Swift 6 工具链）：

```bash
swift build                       # 编译
swift run SnapPlainCoreTests      # 跑文本清洗与画笔渲染自检
./scripts/build-app.sh            # 生成 dist/SnapPlain.app 与 zip 安装包
open dist/SnapPlain.app           # 启动（菜单栏出现取景框图标）
```

开发时也可以直接 `swift run SnapPlain`，不过全局热键和 Info.plist（`LSUIElement`）要打包成 `.app` 后才完全生效。

## 权限与隐私

| 权限 | 用途 | 不给会怎样 |
|---|---|---|
| 屏幕录制 | 截图、文字识别框选 | 无法截图/识别，会弹窗引导去系统设置 |
| 辅助功能 | `⌥⇧V` 清洗后模拟一次 `⌘V` 自动粘贴 | 无法自动粘贴，会弹窗引导授权 |
| 开机启动（可选） | 登录时启动 | 不影响使用 |

不联网、不上传、不收集任何信息。配置只存在本机 `UserDefaults`，截图只写到你指定的本地目录。

> ⚠️ 自行构建时，ad-hoc 签名每次重新签名指纹都会变，系统可能把你之前勾的「屏幕录制」权限作废，需要回系统设置重新勾一次。

## 项目结构

```
Sources/
├── SnapPlainCore/TextSanitizer.swift   纯函数文本清洗（可单测）
├── SnapPlainCore/AnnotationRenderer.swift 画笔笔迹平滑与图像合成（可单测）
└── SnapPlain/
    ├── main.swift / AppDelegate.swift  菜单栏 App 入口 + 热键注册
    ├── StatusBarController.swift       托盘菜单
    ├── Capture/ScreenCapturer.swift    ScreenCaptureKit 抓所有屏幕
    ├── Capture/SelectionOverlay.swift  多屏遮罩 + 拖框选区 + 画笔状态
    ├── Capture/BrushToolbar.swift      微信风格图标面板（布局 + 绘制，支持深色模式 / 图标蓝主题）
    ├── Capture/Annotation.swift        画笔配色与粗细预设
    ├── Capture/CaptureController.swift 裁剪 / 合成笔迹 / 写剪贴板 / 存盘 / 提示条
    ├── PlainText/ClipboardCleaner.swift 剪贴板富文本 → 纯文本
    ├── Settings/                       设置窗口 + 热键录制
    ├── OCR/TextRecognizer.swift        Vision 本地文字识别
    ├── Support/                        Carbon 热键、权限、偏好、开机启动、Toast
    └── ...
Resources/Info.plist · AppIcon.icns
scripts/build-app.sh
Tests/SnapPlainCoreTests/               命令行自检（CLT 没有 XCTest）
```

## License

[MIT](LICENSE) © 2026 isnotry