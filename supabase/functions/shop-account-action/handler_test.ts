// ADR 0059: an admin deletes or resets a shop only with his own password,
// checked at the moment of the action; a wrong password does nothing.
import {
  type ActionKind,
  DatabaseRefusal,
  handleShopAccountAction,
  parseActionInput,
  type PasswordCheck,
  type ShopAccountPorts,
} from "./handler.ts";

function assertEquals(actual: unknown, expected: unknown, message = "") {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a !== e) throw new Error(`${message} expected ${e}, got ${a}`);
}

const admin = "a0000000-0000-4000-8000-000000000001";
const shop = "b0000000-0000-4000-8000-000000000001";
const request = "c0000000-0000-4000-8000-000000000001";
const key = "d0000000-0000-4000-8000-000000000001";

type Log = string[];

function ports(
  log: Log,
  options: {
    admin?: boolean;
    password?: PasswordCheck;
    caller?: boolean;
    runError?: string;
    failKeys?: string[];
    gate?: "ok" | "reject" | "misconfigured";
  } = {},
): ShopAccountPorts {
  return {
    gate: () => options.gate ?? "ok",
    caller: () =>
      Promise.resolve(
        options.caller === false
          ? null
          : { userId: admin, email: "admin@example.test" },
      ),
    isAdmin: () => Promise.resolve(options.admin ?? true),
    checkPassword: (_user, _email, password) => {
      log.push(`password:${password}`);
      return Promise.resolve(options.password ?? "ok");
    },
    openAdminRequest: (by, shopId, kind: ActionKind, requestKey) => {
      log.push(`open:${by}:${shopId}:${kind}:${requestKey}`);
      return Promise.resolve(request);
    },
    run: (requestId, by) => {
      log.push(`run:${requestId}:${by}`);
      if (options.runError) {
        return Promise.reject(new DatabaseRefusal(options.runError));
      }
      return Promise.resolve({
        requestId,
        kind: "delete",
        shopId: shop,
        mediaKeys: ["note-image/x.jpg", "storage:eldafttar-private-notes/y.jpg"],
      });
    },
    removeObject: (objectKey) => {
      log.push(`remove:${objectKey}`);
      return Promise.resolve(!(options.failKeys ?? []).includes(objectKey));
    },
    finish: (requestId) => {
      log.push(`finish:${requestId}`);
      return Promise.resolve();
    },
  };
}

function post(body: unknown, headers: Record<string, string> = {}): Request {
  return new Request("https://example.test/functions/v1/shop-account-action", {
    method: "POST",
    headers: {
      authorization: "Bearer token",
      apikey: "publishable",
      "content-type": "application/json",
      ...headers,
    },
    body: JSON.stringify(body),
  });
}

const approve = { action: "approve", request_id: request, password: "secret" };
const start = {
  action: "start",
  shop_id: shop,
  kind: "reset",
  request_key: key,
  password: "secret",
};

Deno.test("the body is read strictly", () => {
  assertEquals(parseActionInput(approve), {
    action: "approve",
    requestId: request,
    password: "secret",
  });
  assertEquals(parseActionInput({ ...approve, extra: 1 }), null);
  assertEquals(parseActionInput({ ...approve, password: "" }), null);
  assertEquals(parseActionInput({ ...approve, request_id: "x" }), null);
  assertEquals(parseActionInput({ ...start, kind: "wipe" }), null);
  assertEquals(parseActionInput({ ...start, request_key: undefined }), null);
});

Deno.test("approve: the password, then the rows, the media, the finish", async () => {
  const log: Log = [];
  const response = await handleShopAccountAction(post(approve), ports(log));
  assertEquals(response.status, 200);
  assertEquals((await response.json()).status, "done");
  assertEquals(log, [
    "password:secret",
    `run:${request}:${admin}`,
    "remove:note-image/x.jpg",
    "remove:storage:eldafttar-private-notes/y.jpg",
    `finish:${request}`,
  ]);
});

Deno.test("start from the panel opens the admin's request first", async () => {
  const log: Log = [];
  const response = await handleShopAccountAction(post(start), ports(log));
  assertEquals(response.status, 200);
  assertEquals(log[1], `open:${admin}:${shop}:reset:${key}`);
});

Deno.test("a wrong password does nothing", async () => {
  const log: Log = [];
  const response = await handleShopAccountAction(
    post(approve),
    ports(log, { password: "wrong" }),
  );
  assertEquals(response.status, 403);
  assertEquals((await response.json()).code, "wrong_password");
  assertEquals(log, ["password:secret"]);
});

Deno.test("a throttled or unavailable check does nothing", async () => {
  for (const [check, status] of [["throttled", 429], ["unavailable", 503]] as const) {
    const log: Log = [];
    const response = await handleShopAccountAction(
      post(approve),
      ports(log, { password: check }),
    );
    assertEquals(response.status, status);
    assertEquals(log.length, 1);
  }
});

Deno.test("not an admin: refused before the password is tried", async () => {
  const log: Log = [];
  const response = await handleShopAccountAction(
    post(approve),
    ports(log, { admin: false }),
  );
  assertEquals(response.status, 403);
  assertEquals((await response.json()).code, "forbidden");
  assertEquals(log, []);
});

Deno.test("no session, no apikey, a bad body: refused", async () => {
  const log: Log = [];
  assertEquals(
    (await handleShopAccountAction(post(approve), ports(log, { caller: false })))
      .status,
    401,
  );
  assertEquals(
    (await handleShopAccountAction(post(approve), ports(log, { gate: "reject" })))
      .status,
    401,
  );
  assertEquals(
    (await handleShopAccountAction(
      post(approve, { authorization: "" }),
      ports(log),
    )).status,
    401,
  );
  assertEquals(
    (await handleShopAccountAction(post({ action: "approve" }), ports(log)))
      .status,
    400,
  );
  assertEquals(log, []);
});

Deno.test("a media removal that fails leaves the request to finish later", async () => {
  const log: Log = [];
  const response = await handleShopAccountAction(
    post(approve),
    ports(log, { failKeys: ["note-image/x.jpg"] }),
  );
  assertEquals(response.status, 202);
  const body = await response.json();
  assertEquals(body.status, "media_pending");
  assertEquals(body.media_left, 1);
  assertEquals(log.includes(`finish:${request}`), false);
});

Deno.test("database refusals keep their codes", async () => {
  for (const [code, status] of [
    ["request_decided", 409],
    ["not_found", 404],
    ["forbidden", 403],
    ["boom", 503],
  ] as const) {
    const response = await handleShopAccountAction(
      post(approve),
      ports([], { runError: code }),
    );
    assertEquals(response.status, status, code);
  }
});
