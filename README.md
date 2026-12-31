<div align="center">
  <img src="docs/icon.png" width="112" alt="NS2ProDesk">
  <h1>NS2ProDesk</h1>
  <p><strong>专为任天堂 Switch 2 Pro（NS2 Pro）手柄开发的 Mac 键鼠控制工具</strong></p>
  <p>左摇杆定位 · ZL 体感微调 · 辅助吸附 · C 键口述</p>
  <p>Apple Silicon · macOS 14+ · USB-C / Bluetooth LE · MIT</p>
  <p><a href="https://github.com/dbk1998/NS2ProDesk/releases/latest"><b>下载 Mac 版</b></a> · <a href="docs/guide.md">按键与排查指南</a> · <a href="docs/English.md">English</a> · <a href="https://github.com/dbk1998/NS2ProDesk/issues">反馈问题</a></p>
</div>

**NS2ProDesk 是一款专为任天堂 Nintendo Switch 2 Pro（NS2 Pro）手柄开发的开源 macOS 键鼠控制工具。** 支持蓝牙直连和 USB-C 有线连接。按住 C 向编程助手口述需求，用右摇杆翻阅代码，再亲手确认发送。

最难点中的，往往是屏幕上那个小按钮。先用左摇杆移到附近，再按住 ZL 轻转手腕。光标在按钮旁稍停，辅助吸附就会把它移进可点击区域。最后一下，交给你按 A。

**开发者** [YH,the Dreamaker](https://github.com/dbk1998)　·　**界面语言** 简体中文　·　**支持手柄** Nintendo Switch 2 Pro Controller（057E / 2069）

## 第一次试用

1. 从 [Releases](https://github.com/dbk1998/NS2ProDesk/releases/latest) 下载名称以 `macOS-arm64.zip` 结尾的文件，解压后将 NS2ProDesk.app 移到「应用程序」。发布包采用本机临时签名，未经过 Apple Developer ID 签名或公证。若 macOS 拦截，请先阅读 [Apple 的安全说明](https://support.apple.com/zh-cn/102445)，也可以审阅源码后在本机编译。
2. 用 USB-C 数据线连接后按 A。无线使用时拔线，选择「蓝牙」，允许访问，长按手柄顶部 SYNC 到四盏灯来回闪动，随即松开。无需在系统设置里手动配对。
3. 松开摇杆和按键，放平手柄约一秒。先看窗口中的摇杆圆点是否跟手，再审阅辅助功能权限。只有你同意授权并点击「启用键鼠」后，手柄才会操作桌面。
4. 试试在「体感与吸附」中靠近按钮，观察吸附次数。**按 HOME 随时暂停**。重连后需再次启用。

## 从移动到点击

| 操作 | 手柄 |
| --- | --- |
| 移动、滚动 | 左摇杆移动，右摇杆横向或纵向滚动 |
| 瞄准小目标 | 按住 ZL 左右转动或抬低手柄前端，松开即可调整握姿 |
| 吸附 | 在控件边缘停约 75 ms，默认范围 14 pt。只移入目标，点击由你决定 |
| 左击、拖拽、右击 | A 或 ZR 左击，按住拖拽，X 右击 |
| 口述 | 按住 C 触发输入法快捷键，默认 Fn，可改为左或右 Option、右 Control |
| 复制、粘贴 | GL、GR |
| 回车 | 按住 L，点一下方向键 ↓，两秒内按 ZR。松开 L 取消，避免口述后误发送 |

[查看完整映射、体感调节与故障排查](docs/guide.md)

## 兼容性与隐私

- 仅在原装 Switch 2 Pro 手柄上测试。1.2 蓝牙实测约 32 Hz，中位上报间隔约 30 ms。这是数据到达应用的间隔，不代表端到端延迟。USB-C 体感仍待实机验证。
- 蓝牙回退至基础通道时仍可使用按键、摇杆与吸附。体感需原始运动报告。部分自绘界面未公开可识别控件，吸附可能失效。
- 辅助功能授权允许控制其他应用。吸附只检查光标附近的控件类型、几何位置和可用状态。应用不截屏、不录音、不联网，设置保存在本机。语音识别和麦克风选择由系统或输入法处理，其隐私规则另计。
- 关闭窗口后可从菜单栏退出。版本更新后若权限失效，请核对应用来源和路径再决定是否重新授权。

## 从源码构建

在 Apple 芯片 Mac 上安装 Apple Command Line Tools，使用支持 macOS 14 的 Swift 工具链。在仓库根目录执行以下命令，输出到独立目录。

```sh
bash ./test.sh
mkdir -p .build
bash ./build.sh "$PWD/.build/NS2ProDesk.app"
codesign --verify --strict .build/NS2ProDesk.app
```

测试只捕获模拟事件，不向桌面发送按键。无需第三方运行时依赖。

## 参与和许可

欢迎通过 [Issues](https://github.com/dbk1998/NS2ProDesk/issues) 分享设备兼容性与体感体验，或提交 Pull Request。请隐去设备地址、序列号和口述内容。

项目采用 [MIT 许可证](LICENSE)。灵感来自 [DS Control](https://github.com/Lunar13737/ds-control)，感谢 procon2-mac、Switch2Bridge 和 WaveBird 等项目。参见[技术参考](docs/guide.md#技术参考与许可)与[第三方许可](Licenses)。NS2ProDesk 是独立社区项目，与任天堂和 Apple 无隶属关系。
