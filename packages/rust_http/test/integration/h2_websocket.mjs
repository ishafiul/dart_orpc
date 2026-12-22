// A WebSocket over HTTP/2 (RFC 8441) from Node's HTTP/2 client. Sends "hi",
// then closes; prints the answer's status and subprotocol, the text it got
// back, and the close code. Usage: node h2_websocket.mjs <port> <path>
import http2 from 'node:http2';

const [port, path] = process.argv.slice(2);
const session = http2.connect(`http://127.0.0.1:${port}`);

// A short client frame, masked with a key of zeros.
const frame = (opcode, payload) =>
  Buffer.concat([
    Buffer.from([0x80 | opcode, 0x80 | payload.length, 0, 0, 0, 0]),
    payload,
  ]);

session.on('remoteSettings', (settings) => {
  if (!settings.enableConnectProtocol) throw new Error('RFC 8441 is off');
  const stream = session.request({
    ':method': 'CONNECT',
    ':protocol': 'websocket',
    ':path': path,
    'sec-websocket-version': '13',
    'sec-websocket-protocol': 'chat',
  });
  const result = {};
  let unread = Buffer.alloc(0);
  stream.on('response', (headers) => {
    result.status = headers[':status'];
    result.protocol = headers['sec-websocket-protocol'] ?? null;
    if (result.status === 200) stream.write(frame(1, Buffer.from('hi')));
  });
  stream.on('data', (data) => {
    if (result.status !== 200) return;
    unread = Buffer.concat([unread, data]);
    while (unread.length >= 2 && unread.length >= 2 + unread[1]) {
      const opcode = unread[0] & 0x0f;
      const payload = unread.subarray(2, 2 + unread[1]);
      unread = unread.subarray(2 + payload.length);
      if (opcode === 1) {
        result.text = payload.toString();
        stream.write(frame(8, Buffer.from([0x03, 0xe8])));
      } else if (opcode === 8) {
        result.close = payload.readUInt16BE(0);
      }
    }
  });
  stream.on('close', () => {
    console.log(JSON.stringify(result));
    session.destroy();
  });
});
