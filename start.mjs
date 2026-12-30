import fs from 'node:fs';
import path from 'node:path';

// The worker supplies the selected folder from its single configuration
// snapshot. Don't reread mutable app settings or forward its runtime key.
delete process.env.CONTROL_PLANE_API_KEY;
const folder = process.env.DOT_LOCAL_FILES_FOLDER;
delete process.env.DOT_LOCAL_FILES_FOLDER;
if (!folder || !path.isAbsolute(folder) || !fs.statSync(folder).isDirectory()) {
  throw new Error('Use the application to select an existing folder.');
}

// Filesystem 2.5.0 introduced two permanent-delete tools. Preserve the v3
// write-capable tool set, removing those registrations before serving stdio.
// This is the same registration/removal API the upstream read-only mode uses;
// no per-request filtering or schema transformation is added.
const { McpServer } = await import('@modelcontextprotocol/server');
const register = McpServer.prototype.registerTool;
const newDeleteTools = new Set(['delete_file', 'delete_directory']);
McpServer.prototype.registerTool = function (name, ...args) {
  const tool = register.call(this, name, ...args);
  if (newDeleteTools.has(name)) tool.remove();
  return tool;
};
const { main } = await import('@modelcontextprotocol/server-filesystem/dist/index.js');
await main(['--confine-roots', '--', folder]);
