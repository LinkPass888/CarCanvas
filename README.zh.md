<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset=".github/images/icon-rounded-dark.svg"><source media="(prefers-color-scheme: light)" srcset=".github/images/icon-rounded-light.svg"><img src=".github/images/icon-rounded-light.svg" width="128" alt="CarCanvas"></picture>
</p>

<h1 align="center">CarCanvas</h1>

<p align="center">
  <a href="README.md">English</a> ·
  <strong>简体中文</strong> ·
  <a href="README.ja.md">日本語</a>
</p>

<p align="center">
  <a href="https://github.com/LinkPass888/CarCanvas/stargazers"><img src="https://img.shields.io/github/stars/LinkPass888/CarCanvas?label=stars&color=2090E0" alt="Stars"></a>
  <img src="https://img.shields.io/badge/iOS-16.0%20%E2%80%93%2027.4%20Beta%201-30A0E0" alt="iOS 16.0 – 27.4 Beta 1">
  <a href="https://github.com/LinkPass888/CarCanvas/releases"><img src="https://img.shields.io/github/v/release/LinkPass888/CarCanvas?label=release&color=102040" alt="Release"></a>
  <a href="./LICENSE"><img src="https://img.shields.io/github/license/LinkPass888/CarCanvas?label=license&color=405060" alt="License"></a>
</p>


用自己的照片替换 CarPlay 壁纸，支持原始缓存备份与恢复。基于 [hotd0g](https://github.com/lostfnm/hotd0g)。

## 📋 使用要求

- iOS **16.0–27.4 Beta 1**，之后的版本不拦截。

## 📥 安装

未签名 IPA 需要自备 Apple ID 签名。用软件源最省事，装一次之后随版本更新：

```
https://linkpass888.github.io/Sideload/source.json
```

在 [AltStore](https://altstore.io/)、SideStore 或 Feather 里添加这个源，之后直接在源里安装与更新。也可以打开 [侧载入口页](https://linkpass888.github.io/Sideload/) 点按钮自动加源。源里还有 Kazumi 与 AirBeep。

也可以从 [Releases](https://github.com/LinkPass888/CarCanvas/releases/latest) 手动下载 `CarCanvas-v*-unsigned.ipa`，签名安装。

## 🚀 五步上手

1. 在 CarPlay **设置 → 壁纸**中逐个切换图案壁纸，把缓存下载下来。看不到壁纸时先来这一步。

   ![CarPlay 壁纸选择界面](docs/carplay-wallpaper-picker.png)

2. 打开 CarCanvas **壁纸**页，缓存的壁纸会按文件名排成两列（Light 在 Dark 前）。不锁定只能缓存 6 个；点 **锁定** 防系统清除，每锁定一个多存一个，最多 12 个全部存入。顶部有已锁定／未锁定计数和全部锁定／全部解锁。
3. 点目标壁纸下的 **替换** 选择照片，裁剪页可双指缩放（1–5 倍）、双击复位。每个文件单独修改，先在本地暂存；图片左下角的 **×** 只撤销这一张的待应用修改。
4. 点 **应用** 写入待处理修改，应用后会自动注销重载。
5. 重新连接 CarPlay 查看壁纸。

## ⚠️ 已知限制

- **签名 Bundle ID（blobswap）。** 如果签名证书只有一个显式 App ID，或者与其他 hotd0g 工具共存时遇到连接错误，可先用 [YangJiiii/blobswap](https://github.com/YangJiiii/blobswap)（hotd0g 激活助手）激活一次，再在「设置 → 沙盒 Token（blobswap）」粘贴 Token，之后可用任意 Bundle ID 运行。
- **漏洞利用切换。** 设置里可在 worse_query（默认）和 hotd0g 之间切换：worse_query 需要带 App Group 的描述文件，hotd0g 不需要。

## 💾 备份与维护

- 新发现的缓存只在第一次读到时自动备份，之后不再覆盖；壁纸被删，备份也保留。备份在底部 **备份** tab：长按单个备份可预览并单独恢复，也可恢复全部；恢复先暂存，回壁纸页点 **应用** 生效。
- 设置中的 **清除缓存** 会永久删除壁纸缓存、全部备份及修改状态，完成后可选择立即注销重载或稍后。这是维护操作，不是上手步骤。

## 🔨 构建

使用 Xcode 26 与 XcodeGen，或通过 GitHub Actions 构建。仓库只保存源码，IPA 由 CI 生成。

```sh
brew install xcodegen
xcodegen generate
bash scripts/build-unsigned-ipa.sh
```

## 📄 许可与致谢

[GPL-3.0-or-later](LICENSE) · [组件许可](THIRD_PARTY_LICENSES/README.md)

感谢 [hotd0g](https://github.com/lostfnm/hotd0g)、[blobswap](https://github.com/YangJiiii/blobswap) 与 [原始 CarCanvas](https://github.com/Dcsyhi1998/CarCanvas)。

[Telegram 频道](https://t.me/linkpass666) · [爱发电](https://afdian.com/a/linkpass)

仅用于自己的设备，操作前请备份。非 Apple 官方产品。
