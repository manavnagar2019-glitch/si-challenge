import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
const text = path => readFile(new URL(path, import.meta.url),'utf8');
test('Docker explicitly copies both local schemas and allows only runtime context',async()=>{
  const docker=await text('../Dockerfile');
  assert.match(docker,/COPY --chown=node:node package\.json server\.js graffiti-schema\.json litter-schema\.json \.\//);
  assert.match(docker,/USER node/);
  assert.deepEqual((await text('../.dockerignore')).trim().split('\n'),['*','!Dockerfile','!package.json','!server.js','!graffiti-schema.json','!litter-schema.json']);
});
test('active shared scope is additive v2.2; historical v2.1 stays evidence',async()=>{
  const guide=await text('../../.github/copilot-instructions.md');
  assert.match(guide,/Knoxville-CitySourced-Shared-Spec-v2\.2\.0\.md/);
  assert.doesNotMatch(guide,/Scope is \*\*graffiti only\*\*/);
  const spec=await text('../../Knoxville-CitySourced-Shared-Spec-v2.2.0.md');
  assert.match(spec,/1063426/); assert.match(spec,/1063429/); assert.match(spec,/1063434/);
  assert.match(spec,/freshness unverified/i); assert.match(spec,/frontend.*unchanged/i);
});
