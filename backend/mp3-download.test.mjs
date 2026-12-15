import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { writeFile, access } from 'node:fs/promises';
import { createMp3DownloadHandler, runTool } from './mp3-download.mjs';

test('executes a real subprocess and reports a missing executable', async () => {
  await runTool(process.execPath, ['-e', 'process.exit(0)']);
  await assert.rejects(runTool('zynk-nonexistent-tool-239984', []), error => error.status === 503);
});

test('reports source rate limits as retryable HTTP 429', async () => {
  await assert.rejects(runTool(process.execPath, ['-e',
    'console.error("HTTP Error 429: Too Many Requests"); process.exit(1)']),
  error => error.status === 429 && /YouTube/.test(error.message));
});

test('reports tool readiness and caches repeated status checks', async t => {
  let calls = 0;
  const base = await serverFor(t, async (_, args) => {
    calls++;
    if (args[0] === '-version') throw new Error('missing ffmpeg');
  });
  for (let i = 0; i < 2; i++) {
    assert.deepEqual(await (await fetch(`${base}/api/download/status`)).json(),
      { ready: false, tools: { ffmpeg: false, ytDlp: true } });
  }
  assert.equal(calls, 2);
});

async function serverFor(t, run) {
  const handler = createMp3DownloadHandler({ run });
  const server = http.createServer(async (req, res) => {
    if (!await handler(req, res, new URL(req.url, 'http://localhost'))) {
      res.writeHead(404); res.end();
    }
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(() => { server.closeAllConnections(); server.close(); });
  return `http://127.0.0.1:${server.address().port}`;
}

test('rejects injected IDs and wrong methods before launching tools', async t => {
  const base = await serverFor(t, () => assert.fail('must not execute'));
  assert.equal((await fetch(`${base}/api/download/mp3?videoId=x;whoami`, { method: 'POST' })).status, 400);
  assert.equal((await fetch(`${base}/api/download/mp3?videoId=abcdefghijk`)).status, 405);
});

test('serves exact converted bytes, fixed URL and cleans temporary directory', async t => {
  const expected = Buffer.from([0x49, 0x44, 0x33, 1, 2, 3]);
  let output;
  const base = await serverFor(t, async (_, args) => {
    if (args[0] === '-version') return;
    assert.equal(args.at(-1), 'https://www.youtube.com/watch?v=abcdefghijk');
    assert.ok(args.includes('--ignore-config'));
    assert.equal(args[args.indexOf('--extractor-args') + 1], 'youtube:player_skip=webpage');
    assert.equal(args[args.indexOf('--extractor-retries') + 1], '1');
    output = args[args.indexOf('--output') + 1].replace('%(ext)s', 'mp3');
    await writeFile(output, expected);
  });
  const response = await fetch(`${base}/api/download/mp3?videoId=abcdefghijk`, { method: 'POST' });
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('content-type'), 'audio/mpeg');
  assert.equal(response.headers.get('access-control-allow-origin'), '*');
  assert.deepEqual(Buffer.from(await response.arrayBuffer()), expected);
  // The body can arrive just before the handler's finally block completes.
  await new Promise(resolve => setTimeout(resolve, 50));
  await assert.rejects(access(output));
});

test('converts uploaded audio without letting ffmpeg access network protocols', async t => {
  const base = await serverFor(t, async (_, args) => {
    assert.equal(args[args.indexOf('-protocol_whitelist') + 1], 'file,pipe');
    assert.ok(args.includes('-format_whitelist'));
    await writeFile(args.at(-1), Buffer.from('ID3converted'));
  });
  const response = await fetch(`${base}/api/download/convert`, { method: 'POST', body: 'RIFFfake' });
  assert.equal(response.status, 200);
  assert.equal(await response.text(), 'ID3converted');
});

test('returns explicit dependency errors and releases concurrency slot after failure', async t => {
  const base = await serverFor(t, async () => {
    throw Object.assign(new Error('Ferramenta ausente no servidor: ffmpeg.'), { status: 503 });
  });
  for (let i = 0; i < 3; i++) {
    const response = await fetch(`${base}/api/download/mp3?videoId=abcdefghijk`, { method: 'POST' });
    assert.equal(response.status, 503);
    assert.match((await response.json()).error, /ffmpeg/);
  }
});

test('empty uploads are rejected', async t => {
  const base = await serverFor(t, () => assert.fail('must not execute'));
  assert.equal((await fetch(`${base}/api/download/convert`, { method: 'POST' })).status, 400);
});

test('concurrency limit and cancellation abort the running tool', async t => {
  let started = 0;
  let stopped = 0;
  const base = await serverFor(t, (_, __, signal) => new Promise((resolve, reject) => {
    started++;
    signal.addEventListener('abort', () => { stopped++; reject(new Error('aborted')); }, { once: true });
  }));
  const a = new AbortController();
  const b = new AbortController();
  const first = fetch(`${base}/api/download/mp3?videoId=abcdefghijk`, { method: 'POST', signal: a.signal }).catch(() => {});
  const second = fetch(`${base}/api/download/mp3?videoId=abcdefghijk`, { method: 'POST', signal: b.signal }).catch(() => {});
  while (started < 2) await new Promise(resolve => setTimeout(resolve, 10));
  assert.equal((await fetch(`${base}/api/download/mp3?videoId=abcdefghijk`, { method: 'POST' })).status, 429);
  a.abort(); b.abort();
  await Promise.all([first, second]);
  for (let i = 0; i < 50 && stopped < 2; i++) await new Promise(resolve => setTimeout(resolve, 10));
  assert.equal(stopped, 2);
});
