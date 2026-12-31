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

// A procedure can answer with a list.
const recent = await client.todo.recent();
assert.equal(recent[0]?.id, created.id);

// A stream whose connection breaks after each event goes on where it was.
const resumedAfter: (string | null)[] = [];
const breaking: typeof fetch = async (url, init) => {
  resumedAfter.push(new Headers(init?.headers).get('last-event-id'));
  const response = await fetch(url, init);
  const reader = response.body!.getReader();
  let reads = 0;
  const body = new ReadableStream<Uint8Array>({
    async pull(controller) {
      const { done, value } = await reader.read();
      if (done) return controller.close();
      controller.enqueue(value);
      if (++reads === 1) {
        await reader.cancel();
        controller.close();
      }
    },
  });
  return new Response(body, response);
};
const resuming = createClient({
  baseUrl: baseUrl!,
  bearerToken: () => token!,
  fetch: breaking,
  reconnect: { initialDelay: 10 },
}).todo.watchLive();
received = false;
const opening = resuming.next().then((event) => {
  received = true;
  return event;
});
while (!received) {
  await client.todo.update({ id: created.id, completed: true });
  await new Promise((resolve) => setTimeout(resolve, 20));
}
let sequence = (await opening).value!.sequence;
for (let i = 0; i < 2; i++) {
  await client.todo.update({ id: created.id, completed: i === 0 });
  const next = (await resuming.next()).value!;
  assert.equal(next.sequence, sequence + 1);
  sequence = next.sequence;
}
await resuming.return();
assert.equal(resumedAfter[0], null);
assert.ok(resumedAfter.length > 1 && resumedAfter[1] !== null);

const abort = new AbortController();
abort.abort();
await assert.rejects(client.todo.list({ signal: abort.signal }), {
  name: 'AbortError',
});
console.log('typescript client ok');
