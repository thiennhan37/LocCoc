import { spawn } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { parseEnv } from 'node:util';
const cwd=resolve(import.meta.dirname,'../ai-service');
const python=resolve(cwd,process.platform==='win32'?'.venv/Scripts/python.exe':'.venv/bin/python');
if(!existsSync(python)) {
  console.error('Create ai-service/.venv and install ai-service/requirements-dev.txt first.');
  process.exit(1);
}
const testing = process.argv.includes('--test');
const envFile = resolve(cwd, '.env');
const local = !testing && existsSync(envFile) ? parseEnv(readFileSync(envFile, 'utf8')) : {};
const port = process.env.PORT ?? process.env.AI_SERVICE_PORT ?? local.PORT ?? local.AI_SERVICE_PORT ?? '8087';
const env = testing ? process.env : { ...process.env, PORT: port };
const checkpoint = resolve(cwd, 'models/loccoc-hsd-v1.2/epoch-02/checkpoint');
if (!testing && env.MODERATION_MODEL_DIR === undefined && local.MODERATION_MODEL_DIR === undefined && existsSync(checkpoint)) {
  env.MODERATION_MODEL_DIR = checkpoint;
}
const args = testing ? ['-m', 'pytest', '-q'] : [
  '-m', 'uvicorn', 'app.main:app', '--host', '127.0.0.1', '--port', port, '--no-access-log',
  ...(process.argv.includes('--reload') ? ['--reload'] : []),
];
const child = spawn(python, args, {
  cwd, env, stdio: 'inherit', shell: false,
});
child.on('error',()=>{console.error('Cannot start Python AI runtime.');process.exitCode=1;});
child.on('exit',code=>{process.exitCode=code??1;});
for(const signal of ['SIGINT','SIGTERM']) process.on(signal,()=>{child.kill(signal);});
