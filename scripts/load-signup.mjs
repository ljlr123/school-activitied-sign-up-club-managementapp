import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { performance } from 'node:perf_hooks';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const exe = path.join(root, 'cangjie_server', 'build', 'campus_server.exe');
const port = Number(process.env.CAMPUS_LOAD_PORT ?? 18490);
const base = `http://127.0.0.1:${port}`;
const users = Number(process.env.CAMPUS_LOAD_USERS ?? 50);
const seats = Number(process.env.CAMPUS_LOAD_SEATS ?? 10);
const rounds = Number(process.env.CAMPUS_LOAD_ROUNDS ?? 3);
const dbPath = path.join(os.tmpdir(), `campus-load-${process.pid}-${Date.now()}.db`);

function percentile(values, p) {
  if (values.length === 0) return 0;
  const ordered = [...values].sort((a, b) => a - b);
  const index = Math.min(ordered.length - 1, Math.ceil(ordered.length * p) - 1);
  return Math.round(ordered[index] * 100) / 100;
}

async function raw(route, { method = 'GET', token = '', form = null } = {}) {
  const headers = {};
  if (token) headers.Authorization = 'Bearer ' + token;
  let body;
  if (form) {
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    body = new URLSearchParams(form).toString();
  }
  const response = await fetch(base + route, { method, headers, body });
  const text = await response.text();
  let data;
  try {
    data = JSON.parse(text);
  } catch {
    throw new Error(`Invalid JSON for ${route}: ${text.slice(0, 200)}`);
  }
  return { status: response.status, data };
}

async function login(studentId) {
  return raw('/api/auth/login', {
    method: 'POST', form: { studentId, password: 'Campus@2026' }
  });
}

function startServer() {
  return new Promise((resolve, reject) => {
    const server = spawn(exe, [], {
      cwd: root,
      env: {
        ...process.env,
        CAMPUS_PORT: String(port),
        CAMPUS_DB: dbPath,
        CAMPUS_ENV: 'demo',
        CAMPUS_SEED_PASSWORD: 'Campus@2026',
        PATH: 'C:\\Program Files (x86)\\Cangjie\\runtime\\lib\\windows_x86_64_cjnative;' + (process.env.PATH ?? '')
      },
      stdio: ['ignore', 'pipe', 'pipe'],
      windowsHide: true
    });
    let out = '';
    let err = '';
    server.stdout.on('data', (chunk) => { out += String(chunk); });
    server.stderr.on('data', (chunk) => { err += String(chunk); });
    server.once('error', reject);
    server.loadOutput = () => ({ out, err });
    resolve(server);
  });
}

async function waitReady(server) {
  for (let i = 0; i < 200; i++) {
    if (server.exitCode !== null) {
      throw new Error(`server exited. ${JSON.stringify(server.loadOutput())}`);
    }
    try {
      const response = await fetch(`${base}/api/health`);
      if (response.ok) return;
    } catch {
      // Wait for the server to bind.
    }
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  throw new Error(`server did not become ready. ${JSON.stringify(server.loadOutput())}`);
}

function stopServer(server) {
  return new Promise((resolve) => {
    if (server.exitCode !== null) return resolve();
    server.once('exit', resolve);
    server.kill();
    setTimeout(resolve, 2000);
  });
}

if (!fs.existsSync(exe)) {
  throw new Error(`Server binary not found: ${exe}. Run scripts/build-server.ps1 first.`);
}

const server = await startServer();
try {
  await waitReady(server);
  const adminLogin = await login('T0001');
  if (!adminLogin.data.ok) throw new Error('admin login failed: ' + adminLogin.data.message);
  const adminToken = adminLogin.data.token;

  const suffix = String(Date.now()).slice(-7);
  const signupUsers = [];
  for (let i = 0; i < users; i++) {
    signupUsers.push({
      studentId: '9' + suffix + String(i).padStart(2, '0'),
      name: '压力测试同学' + i,
      college: '计算机学院',
      password: 'LoadTest#2026'
    });
  }
  const registration = await Promise.all(signupUsers.map((user) => raw('/api/auth/register', {
    method: 'POST', form: user
  })));
  const tokens = registration.map((item) => item.data.token);
  if (registration.some((item) => item.status !== 201 || !item.data.ok)) {
    throw new Error('registration failed: ' + JSON.stringify(registration.find((item) => item.status !== 201)));
  }

  const roundReports = [];
  let allOk = true;
  for (let round = 0; round < rounds; round++) {
    const created = await raw('/api/publish?' + new URLSearchParams({
      clubId: 'club_cs',
      title: `并发压测 ${round + 1} 第 ${seats} 个名额`,
      location: '测试场地',
      capacity: String(seats)
    }), { method: 'POST', token: adminToken });
    if (!created.data.ok) throw new Error('publish failed: ' + created.data.message);
    const activityId = created.data.snapshot.activities[0].id;

    const starts = [];
    const results = await Promise.all(tokens.map(async (token) => {
      const start = performance.now();
      starts.push(start);
      const result = await raw('/api/signup?' + new URLSearchParams({ activityId }), {
        method: 'POST', token
      });
      return { result, ms: performance.now() - start };
    }));
    const latencies = results.map((item) => item.ms);
    const ok = results.filter((item) => item.result.data.ok);
    const full = results.filter((item) => !item.result.data.ok && item.result.data.code === 'full');
    const other = results.filter((item) => !item.result.data.ok && item.result.data.code !== 'full');
    const statusCounts = {};
    for (const result of results) {
      statusCounts[result.result.status] = (statusCounts[result.result.status] ?? 0) + 1;
    }
    const correct = ok.length === seats && full.length === users - seats && other.length === 0;
    allOk = allOk && correct;
    roundReports.push({
      round: round + 1,
      ok: ok.length,
      full: full.length,
      other: other.length,
      statusCounts,
      p50Ms: percentile(latencies, 0.5),
      p95Ms: percentile(latencies, 0.95),
      maxMs: Math.max(...latencies)
    });
  }

  const summary = {
    users, seats, rounds,
    workers: Number(process.env.CAMPUS_WORKERS ?? 8),
    correct: allOk,
    rounds: roundReports
  };
  console.log(JSON.stringify(summary, null, 2));
  if (!allOk) process.exitCode = 1;
} finally {
  await stopServer(server);
  for (const suffix of ['', '-journal', '-wal', '-shm']) {
    try { fs.rmSync(dbPath + suffix, { force: true }); } catch { /* best effort */ }
  }
}
