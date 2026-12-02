// The benchmark routes on port 18098. Deno.serve runs on one thread.
// GET /plaintext answers `Hello, World!`. GET /headers reads the user agent,
// the languages and the session cookie and answers their sizes as text.
function cookie(header: string | null, name: string): string | undefined {
  if (header === null) return undefined;
  for (const pair of header.split(";")) {
    const at = pair.indexOf("=");
    if (at > 0 && pair.slice(0, at).trim() === name) {
      return pair.slice(at + 1).trim();
    }
  }
  return undefined;
}

const text = { "content-type": "text/plain" };

Deno.serve({ port: 18098, hostname: "127.0.0.1", onListen() {} }, (req) => {
  switch (new URL(req.url).pathname) {
    case "/plaintext":
      return new Response("Hello, World!", { headers: text });
    case "/headers": {
      const agent = req.headers.get("user-agent") ?? "";
      const languages = req.headers.get("accept-language")?.split(",").length ?? 0;
      const session = cookie(req.headers.get("cookie"), "session");
      return new Response(
        `${agent.length} ${languages} ${session?.length ?? 0}`,
        { headers: text },
      );
    }
    default:
      return new Response(null, { status: 404 });
  }
});
