import { spawn } from 'node:child_process';
import { mkdtemp, writeFile, rm, stat } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { pipeline } from 'node:stream/promises';
import { createReadStream, existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const MAX_BYTES = 32 * 1024 * 1024;
const MAX_SECONDS = 1200;
const bundledYtDlp = fileURLToPath(new URL(process.platform === 'win32' ? './yt-dlp.exe' : './yt-dlp', import.meta.url));

export function runTool(command, args, signal) {
  return new Promise((resolve, reject) => {
    if (signal?.aborted) { reject(new Error('Cancelado.')); return; }
    const child = spawn(command, args, {
      windowsHide: true, shell: false, detached: process.platform !== 'win32',
    });
    let diagnostic = '';
    let spawnError;
    const stop = () => {
      if (!child.pid) return;
      if (process.platform === 'win32') {
        // yt-dlp can spawn ffmpeg; stop the entire tree before cleanup.
        const killer = spawn('taskkill', ['/PID', String(child.pid), '/T', '/F'],
          { windowsHide: true, shell: false, stdio: 'ignore' });
        killer.once('error', () => child.kill('SIGKILL'));
      } else {
        try { process.kill(-child.pid, 'SIGKILL'); } catch (_) {}
      }
    };
    signal?.addEventListener('abort', stop, { once: true });
    child.stdout.resume();
    child.stderr.on('data', chunk => { diagnostic = (diagnostic + chunk).slice(-4000); });
    const timer = setTimeout(stop, 180000);
    child.once('error', err => {
      spawnError = Object.assign(new Error(err.code === 'ENOENT'
        ? `Ferramenta ausente no servidor: ${path.basename(command)}.`
        : 'Não foi possível executar a conversão.'), { status: 503 });
    });
    child.once('close', code => {
      clearTimeout(timer);
      signal?.removeEventListener('abort', stop);
      if (spawnError) reject(spawnError);
      else if (code === 0) resolve();
      else {
        console.warn('MP3 tool failed:', diagnostic);
        if (/HTTP Error 429|Too Many Requests/i.test(diagnostic)) {
          reject(Object.assign(new Error('O YouTube limitou as solicitações deste servidor. Tente novamente mais tarde.'), { status: 429 }));
          return;
        }
        reject(Object.assign(new Error('Não foi possível obter ou converter este áudio. Tente novamente.'), { status: 502 }));
      }
    });
  });
}

// Only fixed YouTube URLs or uploaded bytes reach the tools. Never accept a
// caller-controlled URL, shell command or output path.
export function createMp3DownloadHandler({ run = runTool } = {}) {
  let active = 0;
  let toolsCheck;
  let toolsCheckedAt = 0;
  return async function handleMp3(req, res, url) {
    if (url.pathname.startsWith('/api/download/')) {
      res.setHeader('Access-Control-Allow-Origin', '*');
      res.setHeader('Access-Control-Expose-Headers', 'Content-Length, Content-Disposition');
    }
    if (url.pathname === '/api/download/status' && req.method === 'GET') {
      if (!toolsCheck || Date.now() - toolsCheckedAt > 60000) {
        toolsCheckedAt = Date.now();
        toolsCheck = Promise.all([
          run(process.env.FFMPEG_PATH || 'ffmpeg', ['-version']),
          run(process.env.YT_DLP_PATH || (existsSync(bundledYtDlp) ? bundledYtDlp : 'yt-dlp'), ['--version']),
        ].map(p => p.then(() => true, () => false)));
      }
      const [ffmpeg, ytDlp] = await toolsCheck;
      res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
      res.end(JSON.stringify({ ready: ffmpeg && ytDlp, tools: { ffmpeg, ytDlp } }));
      return true;
    }
    if (!['/api/download/mp3', '/api/download/convert'].includes(url.pathname)) return false;
    const jsonError = (status, error) => {
      if (!res.headersSent && !res.destroyed) {
        res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' });
        res.end(JSON.stringify({ error }));
      }
    };
    if (req.method !== 'POST') { jsonError(405, 'Use POST para baixar MP3.'); return true; }
    const video = url.pathname.endsWith('/mp3');
    const id = url.searchParams.get('videoId') || '';
    if (video && !/^[A-Za-z0-9_-]{11}$/.test(id)) {
      jsonError(400, 'Identificador de vídeo inválido.'); return true;
    }
    if (active >= 2) { jsonError(429, 'Servidor ocupado. Tente novamente em instantes.'); return true; }
    active++;
    const abort = new AbortController();
    const cancel = () => { if (!res.writableFinished) abort.abort(); };
    res.on('close', cancel);
    let directory;
    try {
      directory = await mkdtemp(path.join(tmpdir(), 'zynk-mp3-'));
      const output = path.join(directory, 'audio.mp3');
      const ffmpeg = process.env.FFMPEG_PATH || 'ffmpeg';
      if (video) {
        // Check both executables before starting an expensive download.
        await run(ffmpeg, ['-version'], abort.signal);
        const args = ['--ignore-config', '--js-runtimes', `node:${process.execPath}`, '--no-playlist', '--no-progress',
          '--no-cache-dir', '--socket-timeout', '20', '--retries', '1', '--extractor-retries', '1',
          '--sleep-requests', '1.5', '--extractor-args', 'youtube:player_skip=webpage',
          '--max-filesize', String(MAX_BYTES), '--match-filter', `duration <= ${MAX_SECONDS} & !is_live`,
          '-f', 'bestaudio/best', '-x', '--audio-format', 'mp3', '--audio-quality', '192K',
          '--output', path.join(directory, 'audio.%(ext)s')];
        if (process.env.FFMPEG_PATH) args.push('--ffmpeg-location', path.dirname(ffmpeg));
        args.push('--', `https://www.youtube.com/watch?v=${id}`);
        await run(process.env.YT_DLP_PATH || (existsSync(bundledYtDlp) ? bundledYtDlp : 'yt-dlp'), args, abort.signal);
      } else {
        const chunks = [];
        let size = 0;
        for await (const chunk of req) {
          size += chunk.length;
          if (size > MAX_BYTES) throw Object.assign(new Error('Limite de áudio: 32 MB.'), { status: 413 });
          chunks.push(chunk);
        }
        if (!size) throw Object.assign(new Error('Arquivo de áudio vazio.'), { status: 400 });
        const input = path.join(directory, 'input');
        await writeFile(input, Buffer.concat(chunks));
        await run(ffmpeg, ['-nostdin', '-hide_banner', '-loglevel', 'error',
          '-protocol_whitelist', 'file,pipe', '-format_whitelist', 'mp3,wav,flac,ogg,mov,matroska,aac',
          '-i', input, '-vn', '-codec:a', 'libmp3lame',
          '-b:a', '192k', '-fs', String(MAX_BYTES + 1), output], abort.signal);
      }
      const info = await stat(output).catch(() => null);
      if (!info?.size) throw Object.assign(new Error('Áudio indisponível ou acima do limite de 20 minutos.'), { status: 422 });
      if (info.size > MAX_BYTES) throw Object.assign(new Error('MP3 acima do limite de 32 MB.'), { status: 413 });
      if (abort.signal.aborted) return true;
      res.writeHead(200, { 'Content-Type': 'audio/mpeg', 'Content-Length': info.size,
        'Content-Disposition': 'attachment; filename="audio.mp3"', 'Cache-Control': 'no-store' });
      await pipeline(createReadStream(output), res, { signal: abort.signal });
    } catch (error) {
      if (!abort.signal.aborted) jsonError(error.status || 502, error.message);
    } finally {
      res.off('close', cancel);
      if (directory) await rm(directory, { recursive: true, force: true }).catch(console.error);
      active--;
    }
    return true;
  };
}
