# Android 原消息框 · 空格补全

在本机中文普通聊天里，空框显示灰字，按一次空格填入整段，光标留在末尾。直接打字让灰字消失。只填入，不发送；不加第二个输入栏。不必安装插件或主题。

- `;xf` 修复、`;zj` 总结、`;rs` 润色、`;fy` 翻译、`;jc` 检查。
- `;sx` 实现、`;cs` 测试、`;jd` 简短、`;cj` 插件、`;mcp` 排查。
- 输入快捷词再按空格，也可以用 `；总结`。普通文字、中文组词和编辑已有内容不作补全。生成中、断线、带附件或引用时沿用原交互。
- 如有 `local-pocket-kit`，可在 `@p:` 候选出现后按空格填入高亮提示词。旧速填栏在此模式下隐藏。

## 构建与安装

首次使用，请先确认[此 fork 已启用 Actions](https://github.com/Jdkshen/dsh-Go/actions)，再由仓库所有者[上传 `inline-apk.yml` 到指定工作流目录](https://github.com/Jdkshen/dsh-Go/upload/main/.github/workflows)并核对内容。提交后到 [Android · 原框空格补全](https://github.com/Jdkshen/dsh-Go/actions/workflows/inline-apk.yml) 查看进度；之后 main 更新本目录也会触发，或手动 Run workflow。

不依赖 Actions：在干净的 Ubuntu x86_64 构建机上配置 Java 17、Flutter 3.47.7、Android SDK 36、Build Tools 36.0.0、NDK 28.2.13676358、`fonts-noto-cjk` 和 `fonts-noto-cjk-extra`，设置 `ANDROID_HOME` 和 `FLUTTER_ROOT`，从仓库根目录运行 `bash android-inline/build.sh`。结果位于 `dist/`。

成功后在该次运行的 **Artifacts** 下载 `inline-arm64-test-*`，解压并核对 SHA256。仅供个人测试，产物保留一天，不发布 Release。测试包 `io.github.ccch1mneyyy.dsh_app.test` 与正式包并存、数据分开，首次使用需单独配置。不同运行使用的临时签名可能不同，切勿为了安装测试版而卸载正式版。

工作流使用[上游 main 的固定版本 8d197d8](https://github.com/ccch1mneyyy/dsh-Go/commit/8d197d8a9f0f77bdcaf953cc5c05e514425a1032)而不是本 fork 根目录的旧版 `app/`。在新目录还原同一份可编辑源码：

```sh
bash android-inline/prepare.sh ../dsh-inline-src
```

`inline_prompt.dart` 包含本地模板与输入法处理，`composer.patch` 接入原输入框、主聊天和插件栏，`composer_inline_prompt_test.dart` 覆盖采纳及不应触发的情况。更新上游时先检查补丁和测试，再调整 `prepare.sh` 中的版本。

2026-12-29 修改。代码遵守 [AGPL-3.0](../LICENSE)；品牌和吉祥物遵守[上游素材条款](https://github.com/ccch1mneyyy/dsh-Go/blob/8d197d8a9f0f77bdcaf953cc5c05e514425a1032/ASSETS.md)。非官方版本。
