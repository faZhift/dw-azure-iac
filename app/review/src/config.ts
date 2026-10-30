// Settings from the environment (App Service application settings).
// Nothing here is secret: the app holds no secret at all (design section 2)
// - server and account names, and the identity's client ID, are not.

import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

import type { TokenSource } from './tokens.ts';

export interface AzureConfig {
  sqlServer: string;
  sqlDatabase: string;
  storageAccount: string;
  tokenSource: TokenSource;
}

export interface Config {
  port: number;
  buildId: string;
  dataDir: string;
  // The audit workspace's packaged inputs (PR 07-8e): the compliance site,
  // the matter register, the build's test results.
  siteDir: string;
  registerFile: string;
  testEvidenceFile: string;
  store: 'memory' | 'azure';
  azure?: AzureConfig | undefined;
  // prod-dr's dr_mode (PR 07-9): a drill or a failover turns productions
  // off - the drill writes nothing to storage, and in a failover the
  // documents are the read-only secondary.
  drMode: DrMode;
  // The showcase (ADR-0015, decision S-D2): every session is a sandbox -
  // real reads, private writes (src/sandbox.ts) - and the pages say the
  // site is public. SHOWCASE=on in prod and prod-dr only.
  showcase: boolean;
  // The showcase's live content (S-4c): this region's public-showcase
  // container in the evidence account - the nightly posture and the newest
  // public edition. Both or neither; without them the packaged site is
  // served and the posture strip says nothing has been published.
  posture?: { account: string; container: string } | undefined;
  // The final posture and public edition (wind-down W-2, ADR-0016): the
  // package's frozen/ folder, copied by the build from public-showcase and
  // checked against its manifest. Served when posture is not configured
  // and the folder is there.
  frozenDir: string;
}

export type DrMode = 'off' | 'drill' | 'failover';

// The pipeline writes build-id.txt into the package (not an app setting:
// that would be a change outside Terraform, i.e. drift).
function packagedBuildId(): string | undefined {
  try {
    return readFileSync(fileURLToPath(new URL('../build-id.txt', import.meta.url)), 'utf8').trim() || undefined;
  } catch {
    return undefined;
  }
}

function required(env: NodeJS.ProcessEnv, name: string): string {
  const value = env[name];
  if (!value) throw new Error(`STORE=azure needs ${name}`);
  return value;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const store = env.STORE ?? 'memory';
  if (store !== 'memory' && store !== 'azure') throw new Error(`STORE must be memory or azure, not ${store}`);
  const tokenSource = env.TOKEN_SOURCE ?? 'app-service';
  if (tokenSource !== 'app-service' && tokenSource !== 'azure-cli') {
    throw new Error(`TOKEN_SOURCE must be app-service or azure-cli, not ${tokenSource}`);
  }
  const drMode = env.DR_MODE ?? 'off';
  if (drMode !== 'off' && drMode !== 'drill' && drMode !== 'failover') {
    throw new Error(`DR_MODE must be off, drill or failover, not ${drMode}`);
  }
  const showcase = env.SHOWCASE ?? 'off';
  if (showcase !== 'on' && showcase !== 'off') throw new Error(`SHOWCASE must be on or off, not ${showcase}`);
  const postureAccount = env.POSTURE_ACCOUNT ?? '';
  const postureContainer = env.POSTURE_CONTAINER ?? '';
  if (!postureAccount !== !postureContainer) throw new Error('POSTURE_ACCOUNT and POSTURE_CONTAINER are set together, or neither');
  if (postureAccount && !/^[a-z0-9]{3,24}$/.test(postureAccount)) throw new Error('POSTURE_ACCOUNT must be a storage account name');
  if (postureContainer && !/^[a-z0-9](?:[a-z0-9-]{1,61})[a-z0-9]$/.test(postureContainer)) throw new Error('POSTURE_CONTAINER must be a container name');
  return {
    port: Number(env.PORT ?? 8080),
    buildId: env.BUILD_ID ?? packagedBuildId() ?? 'local',
    dataDir: env.DATA_DIR ?? fileURLToPath(new URL('../data/matters', import.meta.url)),
    siteDir: env.SITE_DIR ?? fileURLToPath(new URL('../site', import.meta.url)),
    registerFile: env.REGISTER_FILE ?? fileURLToPath(new URL('../register.json', import.meta.url)),
    testEvidenceFile: env.TEST_EVIDENCE_FILE ?? fileURLToPath(new URL('../evidence/tests.json', import.meta.url)),
    frozenDir: env.FROZEN_DIR ?? fileURLToPath(new URL('../frozen', import.meta.url)),
    store,
    azure:
      store === 'azure'
        ? {
            sqlServer: required(env, 'SQL_SERVER'),
            sqlDatabase: required(env, 'SQL_DATABASE'),
            storageAccount: required(env, 'STORAGE_ACCOUNT'),
            tokenSource,
          }
        : undefined,
    drMode,
    showcase: showcase === 'on',
    posture: postureAccount ? { account: postureAccount, container: postureContainer } : undefined,
  };
}
