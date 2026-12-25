import test from 'node:test';
import assert from 'node:assert/strict';
import { listTopics, store } from '../api.js';

test('最新发布保留服务端游标与排序，拒绝外部地址', async (t) => {
  const feed = { kind: 'newest' };
  store.data.credential = { key: 'demo', clientId: 'mock' };
  t.after(() => { store.data.credential = null; });
  const calls = [];
  t.mock.method(globalThis, 'fetch', async (path) => {
    calls.push(path);
    return Response.json({ topic_list: { topics: [], more_topics_url: '/latest?cursor=a%2Bb' } });
  });
  const first = await listTopics({ feed });
  const last = await listTopics({ feed, moreUrl: first.moreUrl });
  assert.equal(last.moreUrl, null);
  await assert.rejects(listTopics({ feed, moreUrl: 'https://example.org/latest' }));
  assert.deepEqual(calls, [
    '/api/discourse/latest.json?order=created&ascending=false',
    '/api/discourse/latest.json?cursor=a%2Bb&order=created&ascending=false',
  ]);
});
