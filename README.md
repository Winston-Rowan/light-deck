<p align="center"><img src="assets/logo.png" width="112" alt="Light Deck"></p>

# Light Deck · MSI Mystic Light & MCHOSE

用 Windows PowerShell + 本地网页统一控制 **微星主板 Mystic Light**、**迈从 Mix 87-III 键盘** 与 **迈从 K20 音箱** 灯效的小工具。主板走微星官方 **Mystic Light SDK**（MLAPI 接口），键盘与音箱走逆向得到的 **MCHOSE HID 协议**，全部汇聚在同一个本地网页控制台。

![Web 控制台](docs/screenshot.png)

## 支持设备

| 设备 | 识别 | 控制方式 |
|---|---|---|
| MSI 主板（如 B650M BOMBER WIFI） | `MSI_MB` | 微星官方 Mystic Light SDK（MLAPI） |
| MCHOSE Mix 87-III 键盘 | USB `3837:300D` | HID 协议（`mchose/mchose_kb.py`） |
| MCHOSE K20 音箱 | USB `3837:60C4` | HID 协议（`mchose/mchose_k20.py`） |

## 功能

- **本地网页控制台**：`http://127.0.0.1:52700/`，以 Edge 应用窗口打开（默认 1879×1171 居中，重复点击快捷方式也会重新适配）；黑金风格单页，无外部 JS 依赖
- **设备切换**：控制台顶部「主板 / 键盘 / 音箱」三个页签，切换后调色台、灯效、预览表盘都跟随当前设备
- **主板**：26 种灯效风格、HSV 调色、亮度 1–5、速度 1–3，统一控制全部灯区
- **键盘 Mix 87-III**：22 种官方灯效（七彩循环、线性渐变、常亮、呼吸、迪斯科、横向波浪、纵向波浪、中心扩散、星光闪烁、中心回旋、底部升降、往复回弹、按键涟漪、常亮涟漪、按键残影、按键烟花、按键光柱、斜向流光、激光雨、光点闪烁、烟花、三角回弹）、HSV 调色、亮度 20–100、速度 1–3
- **音箱 K20**：7 种官方灯效模式（单色凝光、幻彩逐浪、氛围呼吸、音乐律动、炫彩漾波、纯色旋影、华光漫延）+ 关闭 + HSV 调色 + 亮度 20–100 + 速度 1–10
- **一键开关灯**：底部按钮在「关闭灯效 / 启动灯效」间切换，同时控制主板 + 键盘 + 音箱，自动保存/恢复关灯前的灯效
- **自动化设置**：控制台底栏可直接开关 **定时关灯**（Windows 计划任务 `MSI RGB Off 2200`，默认 22:00，可改时间）与 **开机恢复**（启动文件夹快捷方式），无需手工配置
- **命令行**：`msi-rgb-power.ps1 on|off|toggle|status` 同样覆盖三台设备
- **全静默启动**：快捷方式与计划任务经 `wscript.exe` 隐藏运行，不弹终端窗口
- **命令行工具** `msi-rgb.ps1` 与早期 WinForms 界面 `msi-rgb-gui.ps1` 保留备用

## 环境要求

| 项 | 要求 |
|---|---|
| 系统 | Windows 10 / 11，Windows PowerShell 5.1（系统自带） |
| 依赖软件 | 已安装并运行 **MSI Center**，且装有 **Mystic Light** 组件 |
| 权限 | 必须管理员权限（服务会自行请求提权 / UAC） |
| SDK | `bin\MysticLight_SDK_x64.dll`（x64，微星原厂签名；本仓库自带） |
| 外设控制（可选） | 安装包已内置 `runtime\python`（Python 3.12 + `hidapi`）；源码运行时依次查找 `MCHOSE_PYTHON` 环境变量、`runtime\python\python.exe`、`D:\Python_venv\mchose\Scripts\python.exe`（缺失时仅外设控制不可用，主板控制不受影响） |

> 安装包自带 Python 运行时，无需单独装 Python 即可控制迈从键盘 / 音箱。源码方式运行时可自备 Python 3.12 + `hidapi`（`python -m pip install hidapi`）并设置 `MCHOSE_PYTHON`。

已在 MSI B650M BOMBER WIFI (MS-7E30) / MSI Center 2.0.77.0 / Mystic Light 3.0.36.4 上验证，识别到 3 个灯区：`JRGB1`、`JARGB_V2_1`、`JARGB_V2_2`。

## 工作原理

- 服务通过 `MysticLight_SDK_x64.dll` 的 MLAPI 接口读写灯区；`LEDKeeper2.exe` 以管理员运行，旧版 SDK 通过窗口消息与之通信，因此**调用进程必须是管理员**。
- 非管理员调用时 `MLAPI_Initialize()` 返回 0，但 `MLAPI_GetDeviceInfo()` 会卡约 5 秒后返回 `-2`（超时）；管理员下约 27 ms 返回 0。
- 本地服务只监听 `127.0.0.1:52700`（HTTP），同时提供网页静态文件与 JSON API。

## 安装

从 [GitHub Releases](https://github.com/Winston-Rowan/light-deck/releases) 下载 `LightDeck-Setup-*.exe` 运行安装（安装到 `%LOCALAPPDATA%\Programs\Light Deck`，创建桌面与开始菜单快捷方式，并自带 Python 运行时）。

也可以直接使用本仓库源码：克隆后运行 `scripts\create-desktop-shortcut.ps1` 创建桌面快捷方式，然后双击即可。

## 快速开始

1. 把本仓库放到任意目录（建议路径不含空格以外的特殊字符，例如 `D:\Tools\msi-rgb`）。
2. 确认 MSI Center 与 Mystic Light 正在运行。
3. 创建桌面快捷方式（可选，但推荐）：
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\create-desktop-shortcut.ps1
   ```
   之后双击桌面上的 **MSI RGB 灯效**：会静默请求管理员权限、启动本地服务，并用 Edge 应用窗口打开 `http://127.0.0.1:52700/`。
4. 也可以直接手动启动：
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\msi-rgb-server.ps1
   ```
   加 `-NoBrowser` 可只启动服务、不打开窗口。

## 自动化：自动关灯 / 开机恢复

网页控制台底栏已集成两个开关：**定时关灯**（时间选择 + 开关，自动创建/更新/删除计划任务）和 **开机恢复**（开关自动创建/删除启动项）。也可以通过下面的接口或手工方式配置：

- `GET /api/automation` 查询当前状态
- `POST /api/automation` 提交 `{"autoOff":{"enabled":true,"time":"22:00"},"startupRestore":{"enabled":true}}`

### 每天 22:00 自动关灯

创建 Windows 任务计划程序任务，让它在每天 22:00 运行：

```text
程序：C:\Windows\System32\wscript.exe
参数：//nologo "<仓库目录>\scripts\power-off.vbs"
起始于：<仓库目录>
```

或用 PowerShell 一行创建（普通权限即可，当前用户交互式运行）：

```powershell
$root = (Get-Location).Path
$action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\wscript.exe" -Argument "//nologo `"$root\scripts\power-off.vbs`"" -WorkingDirectory $root
$trigger = New-ScheduledTaskTrigger -Daily -At 22:00
Register-ScheduledTask -TaskName "MSI RGB Off 2200" -Action $action -Trigger $trigger -Force
```

### 开机登录自动恢复

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\create-startup-shortcut.ps1
```

会在用户启动文件夹创建 **MSI RGB 开机恢复** 快捷方式：登录后等待 20 秒（让 MSI Center / LEDKeeper2 加载完成），再运行 `msi-rgb-power.ps1 on` 恢复上次关灯前保存的灯效。

> 所有 `.vbs` 启动器都会按自身位置推导仓库根目录，仓库移动后重新运行对应的创建快捷方式脚本即可。

## 一键开关灯

```powershell
powershell -ExecutionPolicy Bypass -File .\msi-rgb-power.ps1 off     # 关闭全部灯光（先把当前灯效存到 out\power-backup.json）
powershell -ExecutionPolicy Bypass -File .\msi-rgb-power.ps1 on      # 恢复关闭前的状态（无备份则默认暖白常亮）
powershell -ExecutionPolicy Bypass -File .\msi-rgb-power.ps1 toggle  # 当前亮着就关，关着就开
powershell -ExecutionPolicy Bypass -File .\msi-rgb-power.ps1 status  # 查看状态
```

- 服务未运行时会自动拉起（启动约 6–7 秒预热 SDK）。
- `off` 是幂等的：灯已经全关时不会覆盖 `power-backup.json`。
- 日志：`out\power.log`。

## 命令行工具

```powershell
$tool = ".\msi-rgb.ps1"

# 查看设备、灯区、当前状态与支持风格
powershell -ExecutionPolicy Bypass -File $tool list

# 设置灯效：<LED> <风格> <R> <G> <B> [亮度] [速度]
powershell -ExecutionPolicy Bypass -File $tool set JARGB_V2_1 NoAnimation 0 255 0
powershell -ExecutionPolicy Bypass -File $tool set JARGB_V2_1 Breathing 0 128 255 5 2

# 只改颜色 / 关闭
powershell -ExecutionPolicy Bypass -File $tool color JARGB_V2_1 0 255 0
powershell -ExecutionPolicy Bypass -File $tool off JRGB1

# 恢复上一次修改前保存的状态（默认 out\state-backup.json）
powershell -ExecutionPolicy Bypass -File $tool restore
```

- `<LED>` 可以写灯区名（`JARGB_V2_1`）或从 0 开始的索引。
- 每次 `set` / `color` / `off` 前会把全部灯区状态备份到 `out\state-backup.json`，`restore` 可一键还原。
- `Off` 风格下 SDK 拒绝设置颜色（返回 `-103`），脚本已处理：只切风格，不发颜色。

## 支持的灯效风格

`Off, Rainbow, Flame, Meteor, Stack, Breathing, Flashing, NoAnimation, Lightning, CPUTemp, MusicConcert, MusicMusic, MusicRecreation, ColorRing, Planetary, DoubleMeteor, Energy, JCORSAIR_Clock, JCORSAIR_ColorPulse, JCORSAIR_ColorShift, JCORSAIR_ColorWave, JCORSAIR_Visor, RainbowDoubleflashing, Weather, Direct Lighting Control, Direct All Sync`

## 本地 API

| 接口 | 说明 |
|---|---|
| `GET /api/state` | 设备、灯区、当前风格/颜色/亮度/速度、支持风格列表 |
| `POST /api/apply` | `{zones:["JARGB_V2_1"]\|["all"], style, r, g, b, brightness, speed}`（先备份再设置） |
| `POST /api/off` | `{zones:[...]}`（先备份再把风格设为 `Off`） |
| `POST /api/restore` | 从 `out\state-backup.json` 恢复 |
| `POST /api/shutdown` | 关闭本地服务 |
| `GET /api/ping` | 健康检查 |
| `POST /api/mchose/kb` | `{effect, r, g, b, brightness, speed}` — 控制 Mix 87-III 键盘 |
| `POST /api/mchose/k20` | `{mode, r, g, b}` — 控制 K20 音箱 |

HSV→RGB 在浏览器端完成，服务端与硬件仍使用 SDK 要求的 RGB。`GET /api/state` 在原有 `zones` 之外还会返回 `kb` 与 `k20` 的实时状态；`POST /api/off` 与 `/api/restore` 同时作用于主板 + 键盘 + 音箱。

## 文件说明

| 路径 | 说明 |
|---|---|
| `msi-rgb-server.ps1` | 本地 HTTP 服务 + Mystic Light SDK 桥接（网页控制台后端，含 MCHOSE 桥接调用） |
| `mchose\mchose_kb.py` | Mix 87-III 键盘 HID 控制 |
| `mchose\mchose_k20.py` | K20 音箱 HID 控制 |
| `mchose\mchose_bridge.py` | 供 PowerShell 服务端调用的 JSON CLI 桥接 |
| `web\index.html` | 网页前端（黑金风格、三设备切换、HSV 调色、单文件） |
| `msi-rgb-power.ps1` | 一键开关灯 / 状态查看 |
| `msi-rgb.ps1` | 自提权命令行工具 |
| `msi-rgb-gui.ps1` | 早期 WinForms 界面（备用） |
| `bin\MysticLight_SDK_x64.dll` | 微星官方 SDK DLL（x64，Authenticode 签名者 MICRO-STAR INTERNATIONAL CO., LTD.） |
| `scripts\create-desktop-shortcut.ps1` | 创建桌面快捷方式 |
| `scripts\create-startup-shortcut.ps1` | 创建开机恢复快捷方式 |
| `scripts\startup-on.ps1` / `startup-on.vbs` | 登录后延迟 20 秒恢复灯效（VBS 隐藏运行） |
| `scripts\open-controller.vbs` | 桌面快捷方式的隐藏提权启动器 |
| `scripts\elevate-server.vbs` | 服务自提权用的隐藏启动器 |
| `scripts\power-off.vbs` | 22:00 自动关灯的隐藏启动器 |
| `docs\screenshot.png` | 网页控制台截图 |

运行时会自动生成 `out\`（日志、状态备份、`power-backup.json`），属于本地数据，不建议提交。

## 排查与已知事项

- 如果灯区枚举超时或报 `-2`：确认以管理员权限运行，并确认 MSI Center / Mystic Light 组件已启动。
- `LEDKeeper2.exe` 在 `http://localhost:1462/sdk/` 提供的是游戏事件联动用的 SDK v2 HTTP 接口（`/sdk/setting`、`/sdk/loader`、`/sdk/command`、`/sdk/user`），不是直接调灯色的接口。
- SDK 返回码：`0` 成功；`-1` 通用错误；`-2` 超时；`-3` MSI 应用未找到/版本不支持；`-4` 未初始化；`-101` 参数无效；`-102` 设备未找到；`-103` 不支持该功能。
- 桌面快捷方式依赖 `wscript.exe` 运行 VBS 启动器；如果系统禁用了 Windows Script Host，可改为直接运行 `msi-rgb-server.ps1`。
- `bin\MysticLight_SDK_x64.dll` 为微星官方 SDK 文件，版权归 Micro-Star International 所有；本仓库仅随工具附带，方便直接使用。

## 参考

- [SimoDax/MSI-mystic-light-tool](https://github.com/SimoDax/MSI-mystic-light-tool)
- [meskill/mystic-light-sdk](https://github.com/meskill/mystic-light-sdk)
- [MSI Mystic Light 官方页面](https://www.msi.com/Landing/mystic-light-motherboard)

## 作者

- 第一作者：**Winston-Rowan** — [@Winston-Rowan](https://github.com/Winston-Rowan)
- 第二作者：**ZCode**（AI 编程助手）
