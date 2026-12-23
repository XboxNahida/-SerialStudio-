# 串口工作台 · Serial Studio

Windows 上的 Qt Quick 通信调试工具。当前源码版本 **1.4.0**，窗口默认 860×570，最小 760×500（Qt 逻辑像素，随 Windows 缩放显示），支持深浅主题和简约/详细显示。

[下载安装包](https://github.com/XboxNahida/-SerialStudio-/releases) · [使用说明](使用说明.md) · [安装与卸载](安装与卸载说明.md) · [更新机制](版本更新说明.md)

1.4.0 新增四卡首页、会话级 Codex 串口授权、按板固定指令、终端常用指令面板、限量文件预览及离线试解。详见 [1.4.0 变更](release-notes-v1.4.0.md) 和 [布局图册](docs/初版布局/图册.html)。独立指令库维护流程见 [指令库更新说明](指令库更新说明.md)。

## 功能

- 串口 UTF-8 / HEX 收发，常用及自定义波特率、定时发送、DTR/RTS、日志导出。高波特率是否可用取决于转接芯片、驱动和开发板。
- TCP 客户端/服务端、UDP、HTTP(S)、MQTT(S)；文本/JSON、Modbus RTU、自定义帧头尾解析。
- 自定义二进制字段、JSON/CSV 数据解释，文字和图表输出；完整图片、音频、视频文件预览。
- 开发板 I²C、SPI、USB，可选择串口、网络桥接或 Linux SSH 终端。提供 [板端 Python 参考](board/board_agent.py) 和 [桥接说明](桥接协议说明.md)。
- Qt 内置完整交互终端或电脑终端可选，系统与连接方式分开选择，支持跨系统 SSH、USB/网络 ADB、串口、本机 PowerShell/CMD；内置终端支持多会话、清空、复制和粘贴。
- 独立非置顶指令助手，589条分类条目及用户自定义指令，支持收藏、用途搜索、参数填空、详细选项、高级示例和滚轮/方向键/Tab候选，默认只填入不执行。
- 在端口与目标选择处自动探索串口、ADB、USB/盘符、网卡，以及广播和历史设备；主动网段扫描由用户触发。
- 资源管理器式详情列表，统一本地/Windows SMB共享目录、USB/网络 ADB、USB MTP、跨系统 SFTP 文件管理；单文件复制/剪切/粘贴、回读 SHA256 校验、文件及目录永久删除确认。
- 默认显示任务首页，可恢复上次工作页和目标配置。串口简约文本可跨消息拖选，终端滚动时保留选区；低频参数放入高级设置，恢复配置时需手动连接。
- 后台更新检查、手动下载并校验 SHA256、退出并安装、打开卸载向导。安装向导可选择快捷方式。
- 随包提供 ADB/fastboot、OpenSSH 客户端及 Python，设置页支持高级自选路径、按需下载 OpenOCD；自动跟随系统代理，卸载可选择保留或移除受管工具。见[工具链与代理说明](工具链与代理说明.md)。

## 安装

从 [Release](https://github.com/XboxNahida/-SerialStudio-/releases) 下载已发布版本及同名 `.sha256`，或按[安装与卸载说明](安装与卸载说明.md)构建当前源码的安装包。支持 Windows 10/11 x64。安装包未签名，核对来源与 SHA256 后按中文向导安装。升级沿用原安装目录并保留用户配置。

正式版变更、验证范围及已知限制见 [v1.3.0 发布说明](release-notes-v1.3.0.md)，安装包校验值见 Release 同名 `.sha256` 附件。

## 构建与验证

需要 Windows、Qt 6.11.1 MinGW（Quick、Quick Controls、Network、Multimedia、Test、QuickTest）、MinGW 13.1、CMake、Ninja、PowerShell。默认路径为 `C:\Qt\6.11.1\mingw_64` 和 `C:\Qt\Tools`，可通过脚本参数指定。全局 Qt 缺少 SerialPort 时脚本在工程内构建固定版本并校验下载哈希，不修改全局 Qt。

```powershell
& '.\构建.ps1'
& '.\制作安装包.ps1' -SkipBuild
```

前者在工程内获取并校验 SerialPort、libvterm 依赖，运行 CTest 并部署 `release`；后者校验 NSIS 3.11 工具与产物后生成安装包。源码不包含 `deps`、`build`、`release` 和安装包。脱机使用须提前准备工具及下载依赖。

```powershell
python -m unittest discover -s tests -p "test_*.py"
& '.\制作安装包.ps1' -SkipBuild -TestPackage
& '.\tests\验证安装包.ps1' -TestPackage
```

安装测试拒绝覆盖用户已有安装记录；仅在工程内测试目录安装和卸载。`-TestPackage` 可验证隔离快捷方式。更新测试使用模拟网络，发布后的真实下载检查使用 `build\update_tests.exe --live-download`，只下载与校验，不执行安装。

## 验收范围与依赖

构建验证使用25套 CTest，另有板端 Python、指令字典检查，以及隔离安装、重装、升级、快捷方式和卸载验证。此前 ADB/MTP 目录完成实际开发板只读验证，用户已确认 MP257 局域网 SSH 终端和文件访问可用；真实 UART 高波特率长时通信、其他设备认证、板载外设及设备写入仍需按设备验收。

文件复制/剪切仅支持单个普通文件；目录支持永久删除，操作需确认且不进入回收站。USB 文件访问依赖设备开放 ADB 或 MTP 并授予权限，网络文件访问依赖 SFTP 或 Windows 共享。SFTP 粘贴需服务端硬链接扩展支持，不支持会报错并保留源文件；符号链接不生成可操作路径。详见 [文件管理说明](数据解析与文件传输说明.md)。

Qt、FFmpeg、MinGW、NSIS 等依赖说明见 [第三方组件说明](第三方组件说明.md)。界面视觉参考 EvolveUI，源码独立实现。本仓库与其他同名 Serial Studio 项目没有隶属关系。
