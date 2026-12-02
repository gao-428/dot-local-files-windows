import fs from 'node:fs';
import path from 'node:path';
delete process.env.CONTROL_PLANE_API_KEY;
const { main } = await import('@modelcontextprotocol/server-filesystem/dist/index.js');

const config = path.join(process.env.LOCALAPPDATA, 'Codex', 'Dot-Local-Files-Windows', 'folder.txt');
if (!fs.existsSync(config)) throw new Error('Select a working folder in the application first.');
const folder = fs.readFileSync(config, 'utf8');
if (!path.isAbsolute(folder) || !fs.statSync(folder).isDirectory()) {
  throw new Error('Use the application to select an existing folder.');
}
await main(['--confine-roots', '--', folder]);
