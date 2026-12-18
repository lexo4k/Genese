import test from 'node:test';
import assert from 'node:assert/strict';
import { normalizeAdultItem, getLicensedAdultCatalog } from './adult-provider.mjs';

test('rejects adult entries without explicit BR rights', () => {
  assert.equal(normalizeAdultItem({ providerId:'x', title:'Title', type:'movie', contentCategory:'explicit_adult', rightsCleared:true, territories:['US'] }), null);
  assert.equal(normalizeAdultItem({ providerId:'x', title:'Title', type:'movie', contentCategory:'explicit_adult', rightsCleared:false, territories:['BR'] }), null);
});

test('accepts only normalized explicit adult entries licensed in Brazil', () => {
  const item = normalizeAdultItem({ providerId:'vendor-42', title:'Title', type:'movie', contentCategory:'explicit_adult', rightsCleared:true, territories:['BR'], posterUrl:'https://cdn.example/poster.jpg', businessModels:['SVOD'] });
  assert.equal(item.providerId, 'vendor-42');
  assert.equal(item.contentCategory, 'explicit_adult');
  assert.deepEqual(item.businessModels, ['SVOD']);
});

test('fails closed until credentials and Brazil rights flag are configured', async () => {
  const result = await getLicensedAdultCatalog({ type:'movie' }, {});
  assert.equal(result.configured, false);
  assert.deepEqual(result.items, []);
});

test('requires HTTPS provider API', async () => {
  await assert.rejects(() => getLicensedAdultCatalog({ type:'movie' }, { ADULT_PROVIDER_BR_RIGHTS_CONFIRMED:'true', ADULT_PROVIDER_API_URL:'http://provider.example', ADULT_PROVIDER_API_TOKEN:'secret' }), /must_use_https/);
});
