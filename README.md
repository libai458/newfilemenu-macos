# NewFileMenu

轻量、原生的 macOS 访达（Finder）一级右键 **「新建文件…」** 扩展（宿主 App + Finder Sync Extension，打包体积约 **612 KB**）。

## 功能特点

- **一级右键直达**：在桌面、任意文件夹空白处，或选中文件夹/文件时右键即可直接看到 **「新建文件…」**，无需进入二级「快速操作」菜单。
- **自定义文件名**：点击后弹出轻量输入框，默认预填 `未命名.txt` 并自动选中文件名部分，支持直接输入任意扩展名（如 `notes.md`、`app.py`、`sub/config.json`），回车即创建。
- **安全与体验**：若文件已存在会提示直接定位，不会误覆盖；创建完成后自动在访达中选中新文件。
- **免付费账号 / 零第三方依赖**：纯 Swift 原生 `FinderSync` + `AppKit`，扩展保持沙盒运行，通过自定义 URL Scheme（`newfilemenu://`）交由宿主 App 创建文件。

## 环境要求

- macOS 13.0+（Apple Silicon；Intel 可将脚本内 `TARGET` 改为 `x86_64-apple-macos13.0`）
- Xcode Command Line Tools / Swift

## 构建与安装

```bash
chmod +x scripts/build_and_install.sh
./scripts/build_and_install.sh
```

脚本会自动完成：
1. 编译 `NewFileFinderSync.appex` 与宿主 `NewFileMenu.app`
2. 生成应用图标并由内向外签名（优先使用钥匙串中的 `Apple Development` 证书，否则回退 ad-hoc `-`）
3. 安装到 `/Applications/NewFileMenu.app`
4. 通过 `pluginkit` 注册并启用访达扩展

> 如系统升级后右键菜单暂未出现，打开 `/Applications/NewFileMenu.app`，点击 **「启用并刷新访达」** 或在 **系统设置 → 扩展 → 访达** 中勾选 **「新建文件」** 即可。

## 开源协议

基于 [MIT License](LICENSE) 开源。
