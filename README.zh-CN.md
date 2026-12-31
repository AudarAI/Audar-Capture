<p align="center"><a href="README.md">English</a> &nbsp; · &nbsp; <a href="README.ar.md">العربية</a> &nbsp; · &nbsp; <strong>简体中文</strong></p>

<img src="docs/assets/voice.svg" width="100%" alt="Audar Capture — Voice Beyond Words.">

<p align="center"><strong>在 Mac 上用语音输入文字、整理会议记录、查看实时翻译。</strong><br>以阿拉伯语为先，面向全球多语言用户。</p>

<p align="center"><a href="https://www.audarai.com/capture">观看介绍视频</a> · <a href="PRIVACY.md">隐私说明</a> · <a href="ROADMAP.md">产品路线图</a> · <a href="https://github.com/orgs/AudarAI/projects/2/views/1">项目看板</a></p>

## [v0.2.0 · 开发者预览版](https://github.com/AudarAI/Audar-Capture/releases/tag/v0.2.0)

[macOS · Apple silicon (.dmg)](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-macos-arm64.dmg) · [Mac SHA-256](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-macos-arm64.dmg.sha256) · [Windows x64 (.exe)](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-windows-x64-unsigned-preview.exe) · [Linux x86_64 (.AppImage)](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-linux-x86_64-preview.AppImage) · [Ubuntu 24.04 (.deb)](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-linux-x86_64-preview.deb) · [Windows 和 Linux SHA-256 校验值](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/SHA256SUMS)

仅供测试。Windows 安装程序未签名。两种 Linux 安装包均面向 Ubuntu 24.04 x86_64。部分自动化测试未通过。Mac 安装包已使用开发者 ID 签名并通过 Apple 公证。

## 在光标处输入你说的话

将光标放在任意应用的输入框中，按住 <kbd>Fn</kbd> 说话，松开后文字就会插入光标所在位置。写长文时，也可以使用免按键模式。

> 试着说一句<br>
> 我们周四三点开会。

## 随时回顾会议内容

录制会议或导入音视频文件，实时查看转写内容、修改发言人名称、阅读 AI 生成的会议纪要。支持导出 TXT、Markdown 和 SRT 文件，无需专用录音设备。

从 macOS 14.2 起，会议应用启用麦克风时，Audar Capture 可以提醒你开始录音。从 macOS 14.4 起，还可以录制系统音频，保留通话另一端的声音。

## 跨语言交流

在独立窗口中逐句查看实时翻译，或让字幕悬浮在其他应用上方。翻译历史保存在本机，方便日后查阅。

还可以开启剪贴板历史，按 <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>V</kbd> 搜索文字、图片和文件。应用也支持滚动截图、录屏和从菜单栏切换麦克风。

## 语音在哪里处理？

| 功能 | 本机处理 | AudarAI 云端 |
|---|:---:|:---:|
| 语音输入和会议转写 | 支持 | 支持 |
| AI 会议纪要和实时翻译 | — | 支持 |

在搭载 Apple 芯片的 Mac 上，打开「设置 → 语音引擎」，下载 Audar-ASR-V2-Edge 即可在本机转写。另可下载 Audar-Diarization-V1 来区分发言人。本机转写时音频留在设备上，生成 AI 纪要仍需使用云端服务。

云端功能需要 Audar 账号。本地录音、设备端会议和历史记录保存在 `~/.audar`。详见[数据处理说明](PRIVACY.md)。

## 快速开始

目前支持 macOS 12 及以上版本。Windows 和 Linux 仍处于实验阶段，全局快捷键、跨应用文字插入和悬浮面板目前仅支持 macOS。移动版在规划中。

1. 在搭载 Apple 芯片的 Mac 上，打开 [DMG](https://github.com/AudarAI/Audar-Capture/releases/download/v0.2.0/Audar-Capture-0.2.0-macos-arm64.dmg)，将 Audar Capture 拖入「应用程序」文件夹。也可按[开发指南](README.md#installation-and-development)从源码构建。
2. 按提示登录，允许使用麦克风录音，并授予辅助功能权限以便插入文字。
3. 选择语音引擎，在输入框中按住 <kbd>Fn</kbd> 试说一句话。

## 参与开发

目前可以用语音表达想法、记录对话。未来计划支持在执行语音指令前预览并确认操作。语音真实性检测仍在研究阶段。

在[项目看板](https://github.com/orgs/AudarAI/projects/2/views/1)或[任务总览](https://github.com/AudarAI/Audar-Capture/issues/44)中选择任务，先在对应的议题下留言认领，再关联你的拉取请求。

[贡献指南](CONTRIBUTING.md) · [产品理念](MANIFESTO.md) · [架构说明](docs/ARCHITECTURE.md) · [验收测试](docs/ACCEPTANCE.md)

## 许可

Audar Capture 的原创代码采用 [Apache 2.0 许可证](LICENSE)。详见[许可和第三方声明](README.md#license)。

由 [AudarAI](https://audarai.com) 开发。
