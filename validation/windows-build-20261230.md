# Windows 打包验收（2026-12-30）

本机运行已校验候选源码。Node v24.16.0 / npm 11.13.0 / Windows PowerShell 5.1 / 系统 .NET Framework C# 编译器。

第一次在平台沙盒临时目录构建，Node realpath 遇 EPERM，测试正确阻止产出；随后在用户授权候选目录正常运行原 Build.ps1，未跳过测试，退出码 0。

- 官方下载哈希验证、npm ci 12 个包：通过。
- MCP stdio 2.5.0，16 原有工具：通过 28 项；符号链接创建因 Windows EPERM 跳过，未验证 Windows symlink 分支；其余越界读/写/移拒绝与 Roots 约束通过。
- 100,000 字节文本重复 30 次，候选 Windows 本地 P50/P95：read 2.985/3.580 ms，write 2.355/2.903 ms，list 1.118/1.391 ms。不是实际云端延迟，无同机旧版对照，不能宣布相对改善幅度。
- 原子配置 8/8，通过（测试密文而非用户真实 DPAPI）。
- Control plane 27/27，通过，包括本机回环检查。
- 实际 EXE 编译、打包后 WinForms GUI --self-test：通过；未连接真实隧道。

产出 dist/Dot-Local-Files-Windows-x64-candidate.exe，49,177,088 字节。
SHA-256: 5ee4eaa09a4eeb3d723135559def15ebf21b6d9afbda645ffc0ae24c1fe2342e（实际文件与 .sha256 符合）。
未启动新连接或替换旧版。请在无文件操作时断开并关闭旧窗口，再双击候选 EXE，核对工作目录和隧道 ID，连接后测试首次实际读写。
