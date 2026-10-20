// Settings from the environment (App Service application settings).
// Nothing here is secret: the app holds no secret at all (design section 2).

import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

// The pipeline writes build-id.txt into the package (not an app setting:
// that would be a change outside Terraform, i.e. drift).
function packagedBuildId(): string | undefined {
  try {
    return readFileSync(fileURLToPath(new URL('../build-id.txt', import.meta.url)), 'utf8').trim() || undefined;
  } catch {
    return undefined;
  }
}

export interface Config {
  port: number;
  buildId: string;
  dataDir: string;
  store: 'memory';
  drillMode: boolean;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const store = env.STORE ?? 'memory';
  if (store !== 'memory') {
    // The SQL and storage store arrives with production (PR 07-8c).
    throw new Error(`STORE=${store} is not supported yet; use STORE=memory`);
  }
  return {
    port: Number(env.PORT ?? 8080),
    buildId: env.BUILD_ID ?? packagedBuildId() ?? 'local',
    dataDir: env.DATA_DIR ?? fileURLToPath(new URL('../data/matters', import.meta.url)),
    store,
    drillMode: env.DRILL_MODE === 'true',
  };
}
