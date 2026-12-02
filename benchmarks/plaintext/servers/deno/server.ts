// Answers GET /plaintext with `Hello, World!` on port 18098. Deno.serve runs
// on one thread.
Deno.serve({ port: 18098, hostname: "127.0.0.1", onListen() {} }, (req) => {
  if (new URL(req.url).pathname === "/plaintext") {
    return new Response("Hello, World!", {
      headers: { "content-type": "text/plain" },
    });
  }
  return new Response(null, { status: 404 });
});
