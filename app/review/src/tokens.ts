// Microsoft Entra tokens for SQL and Storage - never a password, key or
// connection string (the app holds no secret at all, design section 2).
//   app-service - on App Service: the attached user-assigned identity,
//                 through the platform's local identity endpoint.
//   azure-cli   - on a pipeline agent or the owner's PC: whoever `az` is
//                 signed in as (the pipeline identity, for the integration
//                 tests).

import { execFile } from 'node:child_process';

export const SQL_RESOURCE = 'https://database.windows.net/';
export const STORAGE_RESOURCE = 'https://storage.azure.com/';

export type TokenSource = 'app-service' | 'azure-cli';
export type GetToken = (resource: string) => Promise<string>;

interface Cached {
  token: string;
  expiresAt: number; // ms
}

// Renew five minutes before expiry.
const MARGIN_MS = 5 * 60 * 1000;

export function makeTokenProvider(source: TokenSource, env: NodeJS.ProcessEnv = process.env): GetToken {
  const cache = new Map<string, Cached>();
  const fetchToken = source === 'app-service' ? appServiceToken(env) : azureCliToken;
  return async (resource) => {
    const hit = cache.get(resource);
    if (hit && hit.expiresAt - MARGIN_MS > Date.now()) return hit.token;
    const fresh = await fetchToken(resource);
    cache.set(resource, fresh);
    return fresh.token;
  };
}

function appServiceToken(env: NodeJS.ProcessEnv): (resource: string) => Promise<Cached> {
  const endpoint = env.IDENTITY_ENDPOINT;
  const header = env.IDENTITY_HEADER;
  const clientId = env.AZURE_CLIENT_ID; // the user-assigned identity's client ID (not a secret)
  return async (resource) => {
    if (!endpoint || !header || !clientId) {
      throw new Error('TOKEN_SOURCE=app-service needs IDENTITY_ENDPOINT, IDENTITY_HEADER and AZURE_CLIENT_ID');
    }
    const url = new URL(endpoint);
    url.searchParams.set('resource', resource);
    url.searchParams.set('api-version', '2019-08-01');
    url.searchParams.set('client_id', clientId);
    const res = await fetch(url, { headers: { 'X-IDENTITY-HEADER': header } });
    if (!res.ok) throw new Error(`identity endpoint answered ${res.status} for ${resource}`);
    const body = (await res.json()) as { access_token: string; expires_on: string | number };
    return { token: body.access_token, expiresAt: Number(body.expires_on) * 1000 };
  };
}

function azureCliToken(resource: string): Promise<Cached> {
  return new Promise((resolve, reject) => {
    // shell: Windows runs az as az.cmd. The arguments are fixed strings
    // from this file, never user input.
    execFile(
      'az',
      ['account', 'get-access-token', '--resource', resource, '--query', '{t:accessToken,e:expires_on}', '-o', 'json'],
      { shell: process.platform === 'win32', timeout: 60_000 },
      (err, stdout) => {
        if (err) return reject(new Error(`az could not get a token for ${resource}`));
        try {
          const { t, e } = JSON.parse(stdout) as { t: string; e: number };
          resolve({ token: t, expiresAt: e * 1000 });
        } catch {
          reject(new Error(`az returned no token for ${resource}`));
        }
      },
    );
  });
}
