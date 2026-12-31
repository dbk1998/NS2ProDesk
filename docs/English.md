# NS2ProDesk for macOS

[Download for Apple Silicon](https://github.com/dbk1998/NS2ProDesk/releases/latest) · [简体中文](../README.md) · [Report an issue](https://github.com/dbk1998/NS2ProDesk/issues)

NS2ProDesk is an open-source macOS app built specifically for the Nintendo Switch 2 Pro Controller (NS2 Pro). Use your controller as a mouse, shortcut pad and push-to-talk trigger. The app UI is in Simplified Chinese. Designed for Apple Silicon and macOS 14 or later. Only the original Switch 2 Pro Controller (057E / 2069) has been tested.

## Get started

1. Download the macOS-arm64 ZIP from Releases and extract it. Move NS2ProDesk.app to Applications before opening it. This build is ad-hoc signed, without Apple Developer ID signing or notarization. macOS may block it. Review [Apple’s guidance](https://support.apple.com/en-us/102445) or inspect and build the source yourself.
2. Use a USB-C data cable and press A, or disconnect the cable, choose 蓝牙 (Bluetooth), grant Bluetooth access and hold SYNC until the player LEDs sweep. Release SYNC. Pairing takes place in the app.
3. Leave the controller still for a second with buttons released. Check input before granting Accessibility access. This permission lets the app control other applications. Click 启用键鼠 (Enable) to begin. **Press HOME to pause**. After reconnecting, enable input again. Closing the window leaves the menu bar app running.
4. Move with the left stick. Hold ZL and turn the controller left or right, or lift or lower the USB edge for fine aim. Release ZL to reposition your hands. The 体感与吸附 panel offers speed, inversion, recalibration and snapping adjustments.

| Input | Default action |
| --- | --- |
| Left stick / right stick | Move / scroll |
| A or ZR / X | Left click or hold to drag / right click |
| B / Y | Escape / Backspace |
| GL / GR | Copy / paste |
| C | Hold the configured dictation key. Fn by default, left or right Option and right Control available |
| R / Capture | Tab / Shift-Tab |
| Hold L, tap D-pad down, press ZR within two seconds | Return once. Release L to cancel. Return may submit a message or run a command |

Snapping moves the pointer into a nearby accessible control after a short pause. It never clicks. Custom canvases may lack accessible targets. Bluetooth input measured about 32 Hz on one development Mac. Gyro needs raw motion reports and is unavailable on the fallback channel. USB gyro has not been hardware-verified in this release.

## Privacy and build

NS2ProDesk does not record audio, capture screenshots or send network requests. The active input method handles dictation. Snapping queries local Accessibility roles, enabled states and geometry near the pointer. Settings stay on the Mac.

Install Apple's Command Line Tools and run these commands from the repository root on Apple Silicon.

```sh
bash ./test.sh
mkdir -p .build
bash ./build.sh "$PWD/.build/NS2ProDesk.app"
codesign --verify --strict .build/NS2ProDesk.app
```

Developed by [YH,the Dreamaker](https://github.com/dbk1998). [MIT](../LICENSE) · [Third-party notices](../Licenses) · [References](guide.md#技术参考与许可). Independent project, unaffiliated with Nintendo or Apple.
