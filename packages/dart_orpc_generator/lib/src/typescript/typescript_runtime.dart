/// Type names in [typeScriptRuntime], which generated types may not take.
const typeScriptRuntimeNames = {
  'LostConnection',
  'RpcCallOptions',
  'RpcClientOptions',
  'RpcError',
  'RpcReconnectOptions',
  'RpcResponseError',
  'RpcTransport',
  'StreamEvent',
};

/// The hand-written half of the generated TypeScript file: errors, options
/// and the `fetch` transport.
///
/// It speaks the wire format of `HttpRpcTransport`: a `{method, input}`
/// envelope on `POST /rpc`, `multipart/form-data` for inputs with files, and
/// server-sent events for server streams. It uses only syntax a runtime can
/// strip, so Node and Deno run the file as it is.
const typeScriptRuntime = r'''
/** An error the server answered with, such as `NOT_FOUND`. */
export class RpcError extends Error {
  /** The error code: a built-in one such as `BAD_REQUEST`, or your own. */
  readonly code: string;
  /** The HTTP status; 200 for an error that ended a stream. */
  readonly status: number;
  readonly details: Record<string, unknown> | undefined;

  constructor(
    code: string,
    message: string,
    status: number,
    details?: Record<string, unknown>,
  ) {
    super(message);
    this.name = 'RpcError';
    this.code = code;
    this.status = status;
    this.details = details;
  }
}

/** An answer that is not an RPC envelope, such as a proxy's error page. */
export class RpcResponseError extends Error {
  readonly status: number;

  constructor(message: string, status: number) {
    super(message);
    this.name = 'RpcResponseError';
    this.status = status;
  }
}

export interface RpcClientOptions {
  /** The server, such as `https://api.example.com`; empty for this origin. */
  baseUrl: string;
  /** Appended to `baseUrl`; `/rpc` by default. */
  endpointPath?: string;
  /** Sent with every call. */
  headers?: Record<string, string>;
  /** Asked before every call for the token to send as `authorization`. */
  bearerToken?: () => string | undefined | Promise<string | undefined>;
  /** `include` sends cookies to another origin. */
  credentials?: RequestCredentials;
  /** Replaces the global `fetch`. */
  fetch?: typeof fetch;
  /**
   * Continues server streams after a lost connection; off by default. A
   * stream of a resumable procedure goes on after the last event it
   * delivered, and one that has delivered nothing starts again. Any other
   * stream fails, because starting again would repeat its events.
   */
  reconnect?: RpcReconnectOptions;
}

export interface RpcReconnectOptions {
  /** Failed attempts in a row before the stream fails; 8 by default. */
  maxAttempts?: number;
  /** Milliseconds before the first attempt, doubled each time; 250. */
  initialDelay?: number;
  /** The longest wait in milliseconds; 30000 by default. */
  maxDelay?: number;
}

export interface RpcCallOptions {
  /** Added to, and replacing, the client's headers. */
  headers?: Record<string, string>;
  /** Used instead of the client's token. */
  bearerToken?: string;
  /** Aborts the call, or ends the stream. */
  signal?: AbortSignal;
}

/** Sends calls to the server. The generated clients use it. */
export class RpcTransport {
  readonly #options: RpcClientOptions;

  constructor(options: RpcClientOptions) {
    this.#options = options;
  }

  /** Calls a unary procedure. */
  async call(
    method: string,
    input: unknown,
    options: RpcCallOptions = {},
  ): Promise<unknown> {
    const response = await this.#post(
      method,
      input,
      options,
      'application/json',
    );
    return readEnvelope(await response.text(), response.status);
  }

  /** Subscribes to a server stream. Leaving the loop ends it. */
  async *stream(
    method: string,
    input: unknown,
    options: RpcCallOptions = {},
  ): AsyncGenerator<unknown, void, undefined> {
    const reconnect = this.#options.reconnect;
    let last: StreamEvent | undefined;
    let attempts = 0;
    while (true) {
      const started = Date.now();
      try {
        for await (const event of this.#events(method, input, options, last)) {
          last = event;
          attempts = 0;
          yield event.value;
        }
        return;
      } catch (error) {
        if (!(error instanceof LostConnection)) throw error;
        // A quiet connection that stayed open this long worked.
        if (error.opened && Date.now() - started >= 10000) attempts = 0;
        if (
          !reconnect ||
          options.signal?.aborted ||
          attempts >= (reconnect.maxAttempts ?? 8) ||
          (last && !canResumeAfter(last.id))
        ) {
          throw error.reason;
        }
      }
      attempts++;
      const wait = Math.min(
        (reconnect.initialDelay ?? 250) * 2 ** (attempts - 1),
        reconnect.maxDelay ?? 30000,
      );
      // Spread, so that many clients do not come back together.
      await sleep(wait * (0.8 + Math.random() * 0.4), options.signal);
    }
  }

  /** The events of one connection, after `last` when it resumes. */
  async *#events(
    method: string,
    input: unknown,
    options: RpcCallOptions,
    last: StreamEvent | undefined,
  ): AsyncGenerator<StreamEvent, void, undefined> {
    let response: Response;
    try {
      response = await this.#post(
        method,
        input,
        options,
        'text/event-stream',
        last?.id,
      );
    } catch (error) {
      throw new LostConnection(error, false);
    }
    const type = response.headers.get('content-type') ?? '';
    if (!response.ok || !response.body || !type.startsWith('text/event-stream')) {
      try {
        readEnvelope(await response.text(), response.status);
        throw new RpcResponseError(
          `"${method}" did not answer with a stream.`,
          response.status,
        );
      } catch (error) {
        // What a restarting server, or the proxy in front of it, answers.
        throw [429, 502, 503, 504].includes(response.status)
          ? new LostConnection(error, false)
          : error;
      }
    }
    const reader = response.body.getReader();
    try {
      const decoder = new TextDecoder();
      let buffer = '';
      let event = '';
      let id: string | undefined;
      let data: string[] = [];
      while (true) {
        const { done, value } = await reader.read().catch((error) => {
          throw new LostConnection(error, true);
        });
        if (done) {
          throw new LostConnection(
            new RpcResponseError(
              `"${method}" ended before the server completed it.`,
              response.status,
            ),
            true,
          );
        }
        buffer += decoder.decode(value, { stream: true });
        const lines = buffer.split('\n');
        buffer = lines.pop() ?? '';
        for (const raw of lines) {
          const line = raw.endsWith('\r') ? raw.slice(0, -1) : raw;
          if (line.startsWith('event:')) {
            event = line.slice(6).trim();
          } else if (line.startsWith('id:')) {
            id = line.slice(line.startsWith('id: ') ? 4 : 3);
          } else if (line.startsWith('data:')) {
            data.push(line.slice(line.startsWith('data: ') ? 6 : 5));
          } else if (line === '') {
            const text = data.join('\n');
            const name = event;
            const cursor = id;
            data = [];
            event = '';
            id = undefined;
            if (name === 'dart-orpc-complete') return;
            if (name === 'dart-orpc-error') {
              readEnvelope(text, response.status);
            } else if (text !== '' && (name === '' || name === 'message')) {
              yield { value: JSON.parse(text), id: cursor };
            }
          }
        }
      }
    } finally {
      await reader.cancel().catch(() => undefined);
    }
  }

  async #post(
    method: string,
    input: unknown,
    options: RpcCallOptions,
    accept: string,
    lastEventId?: string,
  ): Promise<Response> {
    const client = this.#options;
    const headers = new Headers(client.headers);
    headers.set('accept', accept);
    const token = options.bearerToken ?? (await client.bearerToken?.());
    if (token !== undefined) headers.set('authorization', `Bearer ${token}`);
    for (const [name, value] of Object.entries(options.headers ?? {})) {
      headers.set(name, value);
    }
    if (lastEventId !== undefined) headers.set('last-event-id', lastEventId);
    const files = new Map<string, Blob>();
    const json = JSON.stringify({
      method,
      input: takeFiles(input, '/input', files) ?? null,
    });
    let body: string | FormData = json;
    if (files.size > 0) {
      // fetch adds the content type, which holds the boundary.
      headers.delete('content-type');
      body = new FormData();
      body.append('json', json);
      for (const [pointer, file] of files) {
        body.append(pointer, file, fileName(file));
      }
    } else {
      headers.set('content-type', 'application/json; charset=utf-8');
    }
    const send = client.fetch ?? fetch;
    return send(
      client.baseUrl.replace(/\/+$/, '') + (client.endpointPath ?? '/rpc'),
      {
        method: 'POST',
        headers,
        body,
        ...(client.credentials && { credentials: client.credentials }),
        ...(options.signal && { signal: options.signal }),
      },
    );
  }
}

interface StreamEvent {
  value: unknown;
  /** Its cursor, when the procedure is resumable. */
  id: string | undefined;
}

/** A stream that ended early because of `reason`. */
class LostConnection extends Error {
  readonly reason: unknown;
  /** Whether the server had answered with a stream. */
  readonly opened: boolean;

  constructor(reason: unknown, opened: boolean) {
    super('The connection was lost.');
    this.reason = reason;
    this.opened = opened;
  }
}

/** Whether a header can carry the cursor `id`. */
function canResumeAfter(id: string | undefined): boolean {
  return id !== undefined && /^[!-~]([ -~]*[!-~])?$/.test(id);
}

function sleep(ms: number, signal: AbortSignal | undefined): Promise<void> {
  return new Promise((resolve, reject) => {
    const stop = () => {
      clearTimeout(timer);
      reject(signal?.reason);
    };
    const timer = setTimeout(() => {
      signal?.removeEventListener('abort', stop);
      resolve();
    }, ms);
    if (signal?.aborted) stop();
    else signal?.addEventListener('abort', stop, { once: true });
  });
}

/** The `data` of an envelope, or its `error` thrown. */
function readEnvelope(text: string, status: number): unknown {
  let envelope: unknown;
  try {
    envelope = JSON.parse(text);
  } catch {
    throw new RpcResponseError('The response is not JSON.', status);
  }
  if (isObject(envelope)) {
    const error = envelope['error'];
    if (isObject(error) && typeof error['code'] === 'string') {
      throw new RpcError(
        error['code'],
        String(error['message'] ?? ''),
        status,
        isObject(error['details']) ? error['details'] : undefined,
      );
    }
    if (status < 400 && 'data' in envelope) return envelope['data'];
  }
  throw new RpcResponseError('The response is not an RPC envelope.', status);
}

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/**
 * `value` with `null` in place of every file, which is added to `files` under
 * the JSON Pointer of its position.
 */
function takeFiles(
  value: unknown,
  pointer: string,
  files: Map<string, Blob>,
): unknown {
  if (value instanceof Blob) {
    files.set(pointer, value);
    return null;
  }
  if (Array.isArray(value)) {
    return value.map((item, i) => takeFiles(item, `${pointer}/${i}`, files));
  }
  if (!isObject(value) || typeof value['toJSON'] === 'function') return value;
  return Object.fromEntries(
    Object.entries(value).map(([key, item]) => {
      const token = key.replaceAll('~', '~0').replaceAll('/', '~1');
      return [key, takeFiles(item, `${pointer}/${token}`, files)];
    }),
  );
}

function fileName(file: Blob): string {
  return 'name' in file && typeof file.name === 'string' ? file.name : 'file';
}
''';
