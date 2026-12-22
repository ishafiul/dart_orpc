// Run by typescript_client_test.dart against a real server: calls it with the
// generated client and fails with a non-zero exit code when an answer is wrong.
import assert from 'node:assert/strict';

import { createClient, RpcError } from '../../typescript/client.ts';

const [baseUrl = '', token = ''] = process.argv.slice(2);
const client = createClient({ baseUrl, bearerToken: async () => token });

const created = await client.todo.create({ title: 'From TypeScript é' });
assert.equal(created.title, 'From TypeScript é');
assert.equal(created.completed, false);
assert.deepEqual(await client.todo.getById({ id: created.id }), created);

const page = await client.todo.page({ limit: 1 });
assert.deepEqual(page.items, [created]);

await assert.rejects(
  client.todo.getById({ id: 9999 }),
  (error) =>
    error instanceof RpcError &&
    error.code === 'NOT_FOUND' &&
    error.status === 404,
);
await assert.rejects(
  client.todo.create({ title: '' }),
  (error) => error instanceof RpcError && error.details !== undefined,
);
await assert.rejects(
  client.todo.list({ bearerToken: 'wrong' }),
  (error) => error instanceof RpcError && error.code === 'UNAUTHORIZED',
);

const attachment = await client.todo.attach({
  id: created.id,
  file: new File([new Uint8Array([1, 2, 3])], 'shot.png', {
    type: 'image/png',
  }),
});
assert.deepEqual(attachment, {
  todoId: created.id,
  filename: 'shot.png',
  contentType: 'image/png',
  size: 3,
});

const seen: number[] = [];
for await (const todo of client.todo.watch()) seen.push(todo.id);
assert.deepEqual(seen, [created.id]);

await assert.rejects(
  client.todo.watchById({ id: 9999 }).next(),
  (error) => error instanceof RpcError && error.code === 'NOT_FOUND',
);

// A stream that never completes ends when the loop is left.
const live = client.todo.watchLive();
let received = false;
const first = live.next().then((event) => {
  received = true;
  return event;
});
// Updates again until the server has the subscription.
while (!received) {
  await client.todo.update({ id: created.id, completed: true });
  await new Promise((resolve) => setTimeout(resolve, 20));
}
assert.equal((await first).done, false);
await live.return();

const abort = new AbortController();
abort.abort();
await assert.rejects(client.todo.list({ signal: abort.signal }), {
  name: 'AbortError',
});
console.log('typescript client ok');
