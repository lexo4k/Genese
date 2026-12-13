import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import net from 'node:net';

async function freePort() {
  return await new Promise((resolve, reject) => {
    const server = net.createServer();
    server.once('error', reject);
    server.listen(0, '127.0.0.1', () => {
      const address = server.address();
      const port = address.port;
      server.close(error => error ? reject(error) : resolve(port));
    });
  });
}

test('playback telemetry accepts safe events and protects admin aggregates', async () => {
  const port = await freePort();
  const dataDir = await mkdtemp(path.join(tmpdir(), 'telaviva-telemetry-'));
  const adminToken = 'test-admin-token-with-at-least-24-characters';
  const signingSecret = 'test-signing-secret-with-at-least-32-characters';
  const baseUrl = `http://127.0.0.1:${port}`;
  const child = spawn(process.execPath, ['server.mjs'], {
    cwd: process.cwd(),
    env: {
      ...process.env,
      PORT: String(port),
      DATA_DIR: dataDir,
      ADMIN_TOKEN: adminToken,
      SIGNING_SECRET: signingSecret,
      PUBLIC_BASE_URL: baseUrl,
      PARTNER_SYNC_INTERVAL_MINUTES: '60',
    },
    stdio: ['ignore', 'ignore', 'pipe'],
  });

  let stderr = '';
  child.stderr.on('data', chunk => { stderr += chunk.toString(); });
  try {
    let healthy = false;
    for (let attempt = 0; attempt < 50; attempt += 1) {
      if (child.exitCode !== null) throw new Error(`media service exited: ${stderr}`);
      try {
        const response = await fetch(`${baseUrl}/health`);
        if (response.ok) { healthy = true; break; }
      } catch {}
      await new Promise(resolve => setTimeout(resolve, 100));
    }
    assert.equal(healthy, true, `media service did not become healthy: ${stderr}`);

    const accepted = await fetch(`${baseUrl}/v1/telemetry/playback`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        event: 'player_source_failed',
        mediaType: 'movie',
        sourceId: 'myembed',
        // Extra personal data must be ignored rather than stored.
        email: 'not-to-be-stored@example.invalid',
        title: 'private title',
      }),
    });
    assert.equal(accepted.status, 202);

    const invalid = await fetch(`${baseUrl}/v1/telemetry/playback`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ event: 'unknown_event', mediaType: 'movie' }),
    });
    assert.equal(invalid.status, 400);

    const forbidden = await fetch(`${baseUrl}/v1/admin/telemetry/playback`);
    assert.equal(forbidden.status, 401);

    const report = await fetch(`${baseUrl}/v1/admin/telemetry/playback`, {
      headers: { authorization: `Bearer ${adminToken}` },
    });
    assert.equal(report.status, 200);
    const body = await report.json();
    assert.equal(body.counts.player_source_failed, 1);
    assert.equal(body.bySource.myembed.player_source_failed, 1);
    assert.equal(JSON.stringify(body).includes('not-to-be-stored@example.invalid'), false);
    assert.equal(JSON.stringify(body).includes('private title'), false);
  } finally {
    if (child.exitCode === null && child.signalCode === null) {
      const exited = new Promise(resolve => child.once('exit', resolve));
      child.kill('SIGTERM');
      await exited;
    }
    await rm(dataDir, { recursive: true, force: true });
  }
});
