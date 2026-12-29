import { spawn } from 'node:child_process';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..');
const python = process.env.FRIEND_EVAL_PYTHON ?? resolve(
  root, 'ai-service', process.platform === 'win32' ? '.venv/Scripts/python.exe' : '.venv/bin/python',
);
if (!existsSync(python)) {
  console.error('Create ai-service/.venv with NumPy, or set FRIEND_EVAL_PYTHON to an installed Python executable path.');
  process.exit(1);
}
const parameters = process.argv.slice(2);
const test = parameters[0] === '--test';
const args = test
  ? ['-m', 'unittest', 'discover', '-s', 'evaluation/friend_recommendation', '-v', ...parameters.slice(1)]
  : ['evaluation/friend_recommendation/evaluate.py', ...parameters];
const child = spawn(python, args, { cwd: root, stdio: 'inherit', shell: false });
child.on('error', () => { console.error('Cannot launch the friend recommendation evaluator.'); process.exitCode = 1; });
child.on('exit', code => { process.exitCode = code ?? 1; });
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => child.kill(signal));
