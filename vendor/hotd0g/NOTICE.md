# NOTICE — 本目录来源与修改

- **上游**：[lostfnm/hotd0g](https://github.com/lostfnm/hotd0g)，作者 Simon Münch (lostfnm)。
- **本目录取自**：作者自己的 [LinkPass888/AirBeep](https://github.com/LinkPass888/AirBeep) 项目里的 `airbeep/Exploit/Hotd0gShim.{h,m}`。那份是 hotd0g 的改写版，专门做成"按路径读写单个文件"的接口，比上游 PoC 更适合本项目的用途。
- **许可证**：`GPL-3.0-or-later`，全文见 [`../../THIRD_PARTY_LICENSES/worse_query-GPL-3.0.txt`](../../THIRD_PARTY_LICENSES/worse_query-GPL-3.0.txt)（与 worse_query 同为 GPL-3.0，共用同一份全文）。
- **取用方式与修改**：原样 vendored `Hotd0gShim.h`、`Hotd0gShim.m` 两个文件，未做任何修改。版权声明与 GPL 头完整保留（Copyright (C) 2026 Simon Münch (lostfnm)）。

## 在本项目中的作用

只用于一件事：读取 `/private/var/mobile/Library/Preferences/com.apple.carplay.plist`，也就是 CarPlay 的车机配对记录。

这个路径不在任何应用容器内。容器作用域的 `worse_query` 扩展在那里会被拒绝（`EPERM`），`cfprefsd` 也不提供该系统域的值。这份 shim 的 `hd_grant_path` 对 `/private/var/mobile/Library` 下的路径走 `hd_fid_grant`，按 **inode 授权父目录**，而不是给文件本身建 bookmark —— 后者在这条路径上会被内核拒绝。

缓存文件的读写仍然全部走 `worse_query`，不经过 hotd0g。所以即使 hotd0g 失效，壁纸替换、裁切、备份与恢复都不受影响，只是无法按车机区分缓存。

## 边界

- 只读这一个固定文件，不接受任何用户输入的路径。
- 不写任何偏好文件。
- 读取结果只用于解析 `pairings` 中的车机名与 `wallpaperIdentifier`。
