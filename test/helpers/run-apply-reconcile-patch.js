'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const [actionArgument, ...patchPaths] = process.argv.slice(2);
const actionFile = path.resolve(actionArgument);

// The action holds exactly one literal block scalar (script: |); node has no YAML parser, so the block is taken as the
// lines after it that are blank or indented deeper than the script: key, with the block's own indentation removed.
const extractScript = (yamlText) => {
  const lines = yamlText.split('\n');
  const starts = lines
    .map((line, index) => ({ index, match: /^(\s*)script: \|\s*$/.exec(line) }))
    .filter(({ match }) => match !== null);
  if (starts.length !== 1) {
    throw new Error(`Expected exactly one "script: |" block in ${actionFile}, found ${starts.length}`);
  }

  const keyIndent = starts[0].match[1].length;
  const body = [];
  for (const line of lines.slice(starts[0].index + 1)) {
    const indent = line.length - line.trimStart().length;
    if (line.trim() !== '' && indent <= keyIndent) {
      break;
    }

    body.push(line);
  }

  const blockIndent = Math.min(...body.filter((line) => line.trim() !== '').map((line) => line.length - line.trimStart().length));
  return body.map((line) => line.slice(blockIndent)).join('\n');
};

const rawDiff = patchPaths.map((filePath) => `:000000 100644 0000000 1234567 A\0${filePath}\0`).join('');

// Only the git commands the action runs are emulated; anything else fails, so a new git call cannot pass unnoticed.
const gitResult = (args) => {
  const command = args.join(' ');
  if (command === 'status --porcelain -z --untracked-files=all' || command === 'ls-files --others --exclude-standard -z') {
    return { exitCode: 0, stdout: '' };
  }

  if (command === 'read-tree HEAD' || /^apply (--cached )?--binary \S+$/.test(command)) {
    return { exitCode: 0, stdout: '' };
  }

  if (command === 'diff --cached --raw -z --no-renames HEAD' || command === 'diff HEAD --raw -z --no-renames') {
    return { exitCode: 0, stdout: rawDiff };
  }

  if (command === 'check-ignore --no-index -z --stdin') {
    return { exitCode: 1, stdout: '' };
  }

  return { exitCode: 128, stdout: '', stderr: `unexpected git command in the harness: ${command}` };
};

const record = (name) => (message) => console.log(`${name}: ${message}`);

const core = {
  error: record('error'),
  info: record('info'),
  notice: record('notice'),
  setFailed: record('setFailed'),
  setOutput: (name, value) => console.log(`setOutput: ${name}=${value}`),
};

const exec = {
  getExecOutput: async (tool, args) => {
    if (tool !== 'git') {
      return { exitCode: 127, stdout: '', stderr: `unexpected tool in the harness: ${tool}` };
    }

    return { stderr: '', ...gitResult(args) };
  },
};

const main = async () => {
  const workDirectory = fs.mkdtempSync(path.join(os.tmpdir(), 'apply-reconcile-patch-'));
  try {
    const patchDirectory = path.join(workDirectory, 'patch');
    const runnerTemp = path.join(workDirectory, 'runner-temp');
    const tree = path.join(workDirectory, 'tree');
    fs.mkdirSync(patchDirectory);
    fs.mkdirSync(runnerTemp);
    fs.writeFileSync(path.join(patchDirectory, 'reconcile.patch'), 'diff --git a/file b/file\n');

    // The action checks each applied file is a regular non-executable file in the working tree, so the stub apply's
    // result is put there.
    for (const filePath of patchPaths) {
      fs.mkdirSync(path.join(tree, path.dirname(filePath)), { recursive: true });
      fs.writeFileSync(path.join(tree, filePath), 'content\n', { mode: 0o644 });
    }

    fs.mkdirSync(tree, { recursive: true });
    process.chdir(tree);
    process.env.PATCH_DIRECTORY = patchDirectory;
    process.env.RUNNER_TEMP = runnerTemp;
    process.env.ALLOWED_PATHS ??= '';
    process.env.PROTECTED_PATHS ??= '';
    process.env.ALLOWED_DELETION_PARENT ??= '';

    const AsyncFunction = Object.getPrototypeOf(async () => {}).constructor;
    const script = extractScript(fs.readFileSync(actionFile, 'utf8'));
    await new AsyncFunction('require', 'core', 'exec', script)(require, core, exec);
  } finally {
    process.chdir(os.tmpdir());
    fs.rmSync(workDirectory, { recursive: true, force: true });
  }
};

main().catch((error) => {
  console.error(`harness error: ${error.stack}`);
  process.exitCode = 1;
});
