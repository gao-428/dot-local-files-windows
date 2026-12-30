# Dot 本地文件连接

> **[v3.1.0](https://github.com/gao-428/dot-local-files-windows/releases/tag/v3.1.0)** · 升级前请断开并退出旧客户端，重新连接前核对授权目录和隧道 ID。

**简体中文** · [English](README.en.md)

让云端 ChatGPT Dot 通过安全隧道读写你在 Windows 上选定的文件夹。客户端内置 Node.js、文件服务和隧道客户端，下载 EXE 后双击即可打开中文界面。

![Windows 客户端截图，左侧显示连接状态，右侧可选择文件夹并填写隧道和密钥](https://raw.githubusercontent.com/gao-428/dot-local-files-windows/c3d8f24c9718e4c71ff392f4f43cc424b33a236b/gui-preview.png)

## 下载

| 文件 | 用途 |
| --- | --- |
| [Windows x64 EXE](https://github.com/gao-428/dot-local-files-windows/releases/download/v3.1.0/Dot-Local-Files-Windows-x64-candidate.exe) | 适用于 Windows 10 / 11 x64 |
| [中文 HTML 说明书](https://github.com/gao-428/dot-local-files-windows/releases/download/v3.1.0/Guide.html) | 下载后用浏览器打开，包含插件表单的逐项填写说明 |
| [SHA-256](https://github.com/gao-428/dot-local-files-windows/releases/download/v3.1.0/Dot-Local-Files-Windows-x64-candidate.exe.sha256) | 校验 Windows 客户端文件 |

[查看所有版本](https://github.com/gao-428/dot-local-files-windows/releases)

## 首次配置

1. 在 OpenAI Platform 创建安全 MCP 隧道，将它关联到 Dot 所在的 ChatGPT 工作区，并复制隧道 ID。[隧道设置](https://platform.openai.com/settings/organization/tunnels)
2. 在同一 Platform 组织创建 **Restricted** 运行密钥，授予 **Tunnels → Read + Use**。[API 密钥设置](https://platform.openai.com/settings/organization/api-keys)
3. 双击 EXE，点 **浏览…** 选择工作文件夹，填入隧道 ID 和运行密钥，点 **连接**。等左侧显示 **已连接云端**。
4. 在 ChatGPT 网页切到同一工作区，打开 **插件 → ＋ → 添加自定义 MCP 服务器**。连接方式选 **隧道**，选自己创建的隧道，身份验证选 **无身份验证**。运行密钥只填在 Windows 窗口。[ChatGPT 插件页](https://chatgpt.com/plugins)
5. 在云端 Dot 中调用插件列出授权目录，再创建并读回一个临时文件，确认文件已写入本机。

首次配置需要工作区支持 Dots 和自定义 MCP。Business 工作区的 Owner 或 Admin 可以创建和发布插件，Platform 隧道权限另行管理。[ChatGPT 自定义 MCP 说明](https://help.openai.com/en/articles/12584461-connecting-custom-mcp-servers-in-chatgpt)

## 日常使用

- **开始使用**　双击 EXE，点 **连接**，保持窗口打开。同一 Windows 用户保存的密钥可以留空复用。
- **更换工作文件夹**　等当前文件操作结束，点 **断开 → 浏览… → 连接**。授权包含所选目录的子文件夹。
- **更换运行密钥**　断开后输入新密钥，再点 **连接**。

遇到连接或插件发现问题时，先查看窗口的 **连接日志**，再按说明书排查。

## 从源码构建

在 Windows 10 / 11 x64 上准备 Windows PowerShell 5.1、系统自带的 .NET Framework 4.x，以及 [Node.js 24 LTS](https://nodejs.org/)（安装时保留 npm 和 PATH）。Node.js 和 npm 用于构建，生成的 EXE 已内置运行时。首次构建需要访问 Node.js 官网、npm 和 GitHub。

```powershell
git clone https://github.com/gao-428/dot-local-files-windows.git
cd dot-local-files-windows
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Build.ps1
```

构建脚本会按锁文件安装依赖，校验下载的 Node.js 与隧道客户端，再打包并启动一次本地界面自检。生成文件在 `dist/Dot-Local-Files-Windows-x64-candidate.exe`。构建不需要隧道 ID 或运行密钥。

| 要修改的部分 | 对应文件 |
| --- | --- |
| 窗口布局、控件和状态提示 | [Dot-Files.ps1](Dot-Files.ps1) |
| 隧道连接、代理和文件服务启动 | [Connect-Dot.ps1](Connect-Dot.ps1)、[start.mjs](start.mjs) |
| EXE 启动与解包、构建流程 | [DotExeLauncher.cs](DotExeLauncher.cs)、[Build.ps1](Build.ps1) |
| EXE 内置说明书 | [Guide.html](Guide.html) |

修改后重新运行构建命令即可。编辑包含中文的 `Dot-Files.ps1` 时，请保留 UTF-8 BOM，以便 Windows PowerShell 5.1 正确读取。目录配置和加密密钥保存在当前 Windows 用户的本地应用数据目录。
