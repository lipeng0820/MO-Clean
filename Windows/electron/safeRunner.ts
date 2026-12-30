import { spawn, type ChildProcess } from 'node:child_process';

/**
 * Windows PowerShell 5.1 Safe-Mode Runner
 *
 * Enforces Iron Laws #1 and #2:
 *  - Strictly Windows PowerShell 5.1 compatible (never emits && or ||; validates scripts in tests).
 *  - NEVER calls Start-Process -Verb RunAs or attempts silent UAC elevation.
 *  - Hard per-command timeout with process-tree termination (taskkill /PID <pid> /T /F on Windows).
 *  - Forces UTF-8 stdout/stderr decoding cleanly.
 */

export interface PSRunResult {
  ok: boolean;
  exitCode: number | null;
  stdout: string;
  stderr: string;
  timedOut: boolean;
  cancelled: boolean;
  durationMs: number;
}

export interface PSRunOptions {
  timeoutMs?: number;
  cwd?: string;
  onStdoutLine?: (line: string) => void;
  onStderrLine?: (line: string) => void;
  signal?: AbortSignal;
}

const FORBIDDEN_PATTERNS: { pattern: RegExp; reason: string }[] = [
  {
    pattern: /Start-Process\b[^\n]*-Verb\s+['"]?RunAs['"]?/i,
    reason: 'Iron Law #1 violation: silent UAC elevation (Start-Process -Verb RunAs) is strictly prohibited.',
  },
  {
    pattern: /\bchkdsk\b[^\n]*(\/f|\/r)/i,
    reason: 'Iron Law #2 violation: disk-locking chkdsk /f /r is prohibited during audit.',
  },
  {
    pattern: /\bsfc\s+\/scannow/i,
    reason: 'Iron Law #2 violation: heavy sfc /scannow is prohibited during read-only audit.',
  },
  {
    pattern: /DISM\b[^\n]*\/RestoreHealth/i,
    reason: 'Iron Law #2 violation: heavy DISM /RestoreHealth is prohibited during read-only audit.',
  },
];

/**
 * Validates that a PowerShell snippet obeys Windows PowerShell 5.1 syntax
 * (no PS 7 pipeline chain operators && / || outside strings) and does not violate Iron Laws.
 */
export function validatePowerShell51Script(script: string, allowMutation = false): { valid: boolean; errors: string[] } {
  const errors: string[] = [];

  for (const rule of FORBIDDEN_PATTERNS) {
    if (rule.pattern.test(script)) {
      errors.push(rule.reason);
    }
  }

  // Strip single-quoted and double-quoted strings and comments before checking for && or ||
  const stripped = script
    .replace(/#[^\n]*/g, '')
    .replace(/'(?:''|[^'])*'/g, "''")
    .replace(/"(?:`"|[^"])*"/g, '""');

  if (/(?:^|[\s;)}])&&(?:\s|$)/.test(stripped) || /(?:^|[\s;)}])\|\|(?:\s|$)/.test(stripped)) {
    errors.push('PowerShell 5.1 syntax error: pipeline chain operators && / || are not supported in Windows PowerShell 5.1; use ; with $LASTEXITCODE / $? checks.');
  }

  if (!allowMutation) {
    if (/\b(Remove-Item|Stop-Process|Stop-Service|Set-Service|Disable-ScheduledTask|Clear-EventLog)\b/i.test(stripped)) {
      errors.push('Iron Law #1 violation: mutating cmdlet detected in read-only audit script.');
    }
  }

  return { valid: errors.length === 0, errors };
}

export function killProcessTree(proc: ChildProcess): void {
  if (!proc.pid) return;
  try {
    if (process.platform === 'win32') {
      spawn('taskkill', ['/PID', String(proc.pid), '/T', '/F'], {
        windowsHide: true,
        stdio: 'ignore',
      });
    } else {
      proc.kill('SIGKILL');
    }
  } catch {
    // ignore already exited
  }
}

export function runPowerShell51(
  script: string,
  options: PSRunOptions = {},
  allowMutation = false
): Promise<PSRunResult> {
  const started = Date.now();
  const check = validatePowerShell51Script(script, allowMutation);
  if (!check.valid) {
    return Promise.resolve({
      ok: false,
      exitCode: -1,
      stdout: '',
      stderr: check.errors.join('\n'),
      timedOut: false,
      cancelled: false,
      durationMs: Date.now() - started,
    });
  }

  if (process.platform !== 'win32') {
    return Promise.resolve({
      ok: false,
      exitCode: -2,
      stdout: '',
      stderr: 'Non-Windows runtime detected; live PowerShell 5.1 execution is only active on Windows 11.',
      timedOut: false,
      cancelled: false,
      durationMs: Date.now() - started,
    });
  }

  const timeoutMs = options.timeoutMs ?? 8000;
  // Prefix UTF-8 encoding setup using strictly PS 5.1 syntax (semicolon separated)
  const wrapped =
    '[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); ' +
    '$OutputEncoding = [System.Text.UTF8Encoding]::new($false); ' +
    "$ErrorActionPreference = 'SilentlyContinue'; " +
    script;

  const encoded = Buffer.from(wrapped, 'utf16le').toString('base64');

  return new Promise<PSRunResult>((resolve) => {
    const proc = spawn(
      'powershell.exe',
      ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', encoded],
      {
        cwd: options.cwd,
        windowsHide: true,
        stdio: ['ignore', 'pipe', 'pipe'],
      }
    );

    let stdout = '';
    let stderr = '';
    let timedOut = false;
    let cancelled = false;
    let settled = false;

    const finish = (exitCode: number | null) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      if (options.signal) {
        options.signal.removeEventListener('abort', onAbort);
      }
      resolve({
        ok: !timedOut && !cancelled && exitCode === 0,
        exitCode,
        stdout,
        stderr,
        timedOut,
        cancelled,
        durationMs: Date.now() - started,
      });
    };

    const onAbort = () => {
      cancelled = true;
      killProcessTree(proc);
      finish(null);
    };

    if (options.signal) {
      if (options.signal.aborted) {
        onAbort();
        return;
      }
      options.signal.addEventListener('abort', onAbort, { once: true });
    }

    const timer = setTimeout(() => {
      timedOut = true;
      killProcessTree(proc);
      finish(null);
    }, timeoutMs);

    proc.stdout.setEncoding('utf8');
    proc.stderr.setEncoding('utf8');

    let outBuf = '';
    proc.stdout.on('data', (chunk: string) => {
      stdout += chunk;
      if (options.onStdoutLine) {
        outBuf += chunk;
        const lines = outBuf.split(/\r?\n/);
        outBuf = lines.pop() ?? '';
        for (const line of lines) {
          options.onStdoutLine(line);
        }
      }
    });

    let errBuf = '';
    proc.stderr.on('data', (chunk: string) => {
      stderr += chunk;
      if (options.onStderrLine) {
        errBuf += chunk;
        const lines = errBuf.split(/\r?\n/);
        errBuf = lines.pop() ?? '';
        for (const line of lines) {
          options.onStderrLine(line);
        }
      }
    });

    proc.on('error', (err) => {
      stderr += err.message;
      finish(-1);
    });

    proc.on('close', (code) => {
      if (outBuf && options.onStdoutLine) options.onStdoutLine(outBuf);
      if (errBuf && options.onStderrLine) options.onStderrLine(errBuf);
      finish(code);
    });
  });
}

export function safeParseJson<T>(raw: string, fallback: T): T {
  const trimmed = raw.trim();
  if (!trimmed) return fallback;
  try {
    return JSON.parse(trimmed) as T;
  } catch {
    // Attempt extracting outermost JSON object/array if stray warning text leaked
    const firstObj = trimmed.indexOf('{');
    const firstArr = trimmed.indexOf('[');
    let start = -1;
    if (firstObj >= 0 && firstArr >= 0) start = Math.min(firstObj, firstArr);
    else start = Math.max(firstObj, firstArr);
    if (start >= 0) {
      const lastObj = trimmed.lastIndexOf('}');
      const lastArr = trimmed.lastIndexOf(']');
      const end = Math.max(lastObj, lastArr);
      if (end > start) {
        try {
          return JSON.parse(trimmed.slice(start, end + 1)) as T;
        } catch {
          return fallback;
        }
      }
    }
    return fallback;
  }
}
