# Dot Local Files for Windows

> **[v3.1.0](https://github.com/gao-428/dot-local-files-windows/releases/tag/v3.1.0)** · Exit the previous client before upgrading. Verify the shared folder and tunnel ID before reconnecting.

[简体中文](README.md) · **English**

Give your cloud-based ChatGPT Dot read and write access to a folder you select on Windows through an OpenAI Secure MCP Tunnel. The executable bundles Node.js, the filesystem service, and the tunnel client. Double-click it to open the Chinese-language desktop interface.

![Windows client showing connection status on the left and folder, tunnel, and key settings on the right](https://raw.githubusercontent.com/gao-428/dot-local-files-windows/c3d8f24c9718e4c71ff392f4f43cc424b33a236b/gui-preview.png)

## Downloads

| File | Purpose |
| --- | --- |
| [Windows x64 executable](https://github.com/gao-428/dot-local-files-windows/releases/download/v3.1.0/Dot-Local-Files-Windows-x64-candidate.exe) | For Windows 10 or 11 on x64 |
| [HTML setup guide (Chinese)](https://github.com/gao-428/dot-local-files-windows/releases/download/v3.1.0/Guide.html) | Open in a browser for field-by-field plugin setup |
| [SHA-256](https://github.com/gao-428/dot-local-files-windows/releases/download/v3.1.0/Dot-Local-Files-Windows-x64-candidate.exe.sha256) | Verify the Windows executable |

[Browse all releases](https://github.com/gao-428/dot-local-files-windows/releases)

## First-time setup

1. Create a Secure MCP Tunnel in OpenAI Platform, associate it with the ChatGPT workspace that contains your Dot, and copy the tunnel ID. [Tunnel settings](https://platform.openai.com/settings/organization/tunnels)
2. In the same Platform organization, create a **Restricted** runtime API key with **Tunnels → Read + Use**. [API key settings](https://platform.openai.com/settings/organization/api-keys)
3. Open the executable, select a folder with **浏览…** (Browse), enter the tunnel ID and key, and click **连接** (Connect). Wait for **已连接云端** (Connected to cloud).
4. On ChatGPT web, switch to the same workspace and open **Plugins → ＋ → Add custom MCP server**. Select **Tunnel**, choose your tunnel, and set authentication to **No authentication** for this MCP server. Enter the runtime key in the Windows application only. [ChatGPT Plugins](https://chatgpt.com/plugins)
5. In your Dot conversation, ask it to list the authorized folder, create a temporary text file, and read it back. Verify the file appears in the selected Windows folder.

Your workspace needs access to Dots and custom MCP plugins. Business workspace owners and admins can create and publish custom plugins. Platform tunnel permissions are managed separately. [ChatGPT custom MCP documentation](https://help.openai.com/en/articles/12584461-connecting-custom-mcp-servers-in-chatgpt)

## Everyday use

- **Connect**　Open the executable and click **连接** (Connect). Keep the window open. You can leave the key field blank after saving a key under the same Windows account.
- **Change folders**　Wait for file operations to finish, disconnect, browse to the new folder, and reconnect. The selected folder and its subfolders are in scope.
- **Rotate the runtime key**　Disconnect, enter the new key, and reconnect.

For connection or plugin discovery errors, open **连接日志** (Connection log) and follow the setup guide.

## Build from source

Use Windows 10 or 11 x64 with Windows PowerShell 5.1, the Windows .NET Framework 4.x, and [Node.js 24 LTS](https://nodejs.org/) with npm on PATH. The build machine needs Node.js and npm. The resulting executable bundles its runtime. The first build needs access to the Node.js website, npm, and GitHub.

```powershell
git clone https://github.com/gao-428/dot-local-files-windows.git
cd dot-local-files-windows
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Build.ps1
```

The build installs locked npm dependencies, verifies the downloaded Node.js and tunnel client, packages the executable, and runs a local GUI smoke test. The result is `dist/Dot-Local-Files-Windows-x64-candidate.exe`. Building requires no tunnel ID or runtime API key.

| What to change | Files |
| --- | --- |
| Window layout, controls, and status text | [Dot-Files.ps1](Dot-Files.ps1) |
| Tunnel, proxy, and filesystem service startup | [Connect-Dot.ps1](Connect-Dot.ps1), [start.mjs](start.mjs) |
| EXE launcher, extraction, and packaging | [DotExeLauncher.cs](DotExeLauncher.cs), [Build.ps1](Build.ps1) |
| Built-in setup guide | [Guide.html](Guide.html) |

Run the build again after editing. Keep the UTF-8 BOM in `Dot-Files.ps1` so Windows PowerShell 5.1 reads the Chinese strings correctly. The folder setting and encrypted runtime key live in the current Windows user's local application data directory.
