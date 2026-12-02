# Dot Local Files for Windows

[简体中文](README.md) · **English**

Give your cloud-based ChatGPT Dot read and write access to a folder you select on Windows through an OpenAI Secure MCP Tunnel. The executable bundles Node.js, the filesystem service, and the tunnel client. Double-click it to open the Chinese-language desktop interface.

![Windows client showing connection status on the left and folder, tunnel, and key settings on the right](gui-preview.png)

## Downloads

| File | Purpose |
| --- | --- |
| [Windows x64 executable](https://github.com/gao-428/dot-local-files-windows/releases/latest/download/Dot-Local-Files-Windows-x64-v3.exe) | For Windows 10 or 11 on x64 |
| [HTML setup guide (Chinese)](https://github.com/gao-428/dot-local-files-windows/releases/latest/download/Dot-Local-Files-Guide-zh-CN.html) | Open in a browser for field-by-field plugin setup |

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
