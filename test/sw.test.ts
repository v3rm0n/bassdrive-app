import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { runInNewContext } from "node:vm";

test("upgrade preserves other caches and serves the shell offline", async () => {
  const handlers = new Map<string, (event: {
    request?: Pick<Request, "method" | "headers" | "mode" | "url">;
    waitUntil?: (promise: Promise<unknown>) => void;
    respondWith?: (value: Promise<unknown>) => void;
  }) => void>();
  const current = "bassdrive-static-__BUILD_VERSION__";
  const names = new Set([current, "bassdrive-static-old", "bassdrive-api-v1", "other"]);
  const origin = "https://example.org";
  runInNewContext(readFileSync(new URL("../web/sw.js", import.meta.url), "utf8"), {
    URL,
    self: {
      addEventListener: handlers.set.bind(handlers),
      clients: { claim() {} },
      location: { origin },
    },
    caches: {
      keys: async () => [...names],
      delete: async (name: string) => names.delete(name),
      open: async (name: string) => {
        assert.equal(name, current);
        return { match: async (key: string) => key === "index.html" ? "shell" : null };
      },
    },
    fetch: async () => { throw new Error("offline"); },
  });
  const pending: Promise<unknown>[] = [];
  const waitUntil = (promise: Promise<unknown>) => { pending.push(promise); };
  handlers.get("activate")!({ waitUntil });
  await Promise.all(pending);
  assert.deepEqual([...names], [current, "other"]);

  for (const request of [
    ...["api", "schedule", "archive/monday"].map((feed) => new Request("https://bd.maido.io/v2/" + feed + ".json")),
    new Request(origin + "/audio", { headers: { Range: "bytes=0-" } }),
    new Request(origin, { method: "POST" }),
  ]) {
    handlers.get("fetch")!({ request, respondWith: () => assert.fail(request.url) });
  }
  let response: Promise<unknown> | undefined;
  handlers.get("fetch")!({
    request: { url: origin, method: "GET", headers: new Headers(), mode: "navigate" },
    waitUntil,
    respondWith: (value) => { response = value; },
  });
  assert.equal(await response, "shell");
  await Promise.all(pending);
});
