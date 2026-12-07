// Account deletion and account reset by a platform admin (ADR 0059; owner
// notes A2.2, A2.3 and B5 supplied on 2026-12-07).
//
// The panel sends the admin's own password with each action. The function
// checks it with Supabase Auth at the moment of the action (decision 3: a
// check in the browser alone is not a control), then runs the service-only
// executor and removes the shop's media from R2 and from the legacy notes
// bucket. A run stopped before the media are gone is finished by sending the
// same request again: the executor returns what is left.

export type ActionKind = "delete" | "reset";

export type ActionInput =
  | { action: "approve"; requestId: string; password: string }
  | {
    action: "start";
    shopId: string;
    kind: ActionKind;
    requestKey: string;
    password: string;
  };

export type RunResult = {
  requestId: string;
  kind: ActionKind;
  shopId: string;
  mediaKeys: string[];
};

export type PasswordCheck = "ok" | "wrong" | "throttled" | "unavailable";

/// A refusal of the database, by its message.
export class DatabaseRefusal extends Error {
  readonly code: string;

  constructor(code: string) {
    super(code);
    this.code = code;
  }
}

export type ShopAccountPorts = {
  /// "ok", "reject" (bad or missing apikey) or "misconfigured".
  gate(request: Request): "ok" | "reject" | "misconfigured";
  /// The signed-in caller of the bearer token, or null.
  caller(token: string): Promise<{ userId: string; email: string } | null>;
  /// Whether the bearer's user is a platform admin, read as that user.
  isAdmin(token: string): Promise<boolean>;
  /// The admin's own password, checked by Auth for that user id.
  checkPassword(
    userId: string,
    email: string,
    password: string,
  ): Promise<PasswordCheck>;
  openAdminRequest(
    admin: string,
    shopId: string,
    kind: ActionKind,
    requestKey: string,
  ): Promise<string>;
  run(requestId: string, admin: string): Promise<RunResult>;
  /// Removes one object; true when it is gone (a missing object is gone).
  removeObject(key: string): Promise<boolean>;
  finish(requestId: string): Promise<void>;
};

export const maxBodyBytes = 4 * 1024;

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

export const corsHeaders: Record<string, string> = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "POST, OPTIONS",
  "access-control-allow-headers":
    "authorization, apikey, content-type, x-client-info",
  "access-control-max-age": "86400",
  "cache-control": "no-store",
};

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "content-type": "application/json" },
  });
}

function refuse(status: number, code: string): Response {
  return json(status, { code });
}

/// The body, strictly: exact keys, uuids, a non-empty password.
export function parseActionInput(body: unknown): ActionInput | null {
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    return null;
  }
  const row = body as Record<string, unknown>;
  const keys = Object.keys(row).sort().join(",");
  const password = row.password;
  if (
    typeof password !== "string" || password.length === 0 ||
    password.length > 1024
  ) {
    return null;
  }
  if (row.action === "approve" && keys === "action,password,request_id") {
    const requestId = row.request_id;
    if (typeof requestId !== "string" || !uuidPattern.test(requestId)) {
      return null;
    }
    return { action: "approve", requestId, password };
  }
  if (
    row.action === "start" &&
    keys === "action,kind,password,request_key,shop_id"
  ) {
    const { shop_id: shopId, kind, request_key: requestKey } = row;
    if (
      typeof shopId !== "string" || !uuidPattern.test(shopId) ||
      typeof requestKey !== "string" || !uuidPattern.test(requestKey) ||
      (kind !== "delete" && kind !== "reset")
    ) {
      return null;
    }
    return { action: "start", shopId, kind, requestKey, password };
  }
  return null;
}

const refusalStatus: Record<string, number> = {
  invalid_input: 400,
  forbidden: 403,
  not_found: 404,
  request_open: 409,
  request_decided: 409,
  request_key_reused: 409,
};

async function readBody(request: Request): Promise<unknown> {
  const declared = Number(request.headers.get("content-length") ?? "0");
  if (declared > maxBodyBytes) throw new Error("too_large");
  const text = await request.text();
  if (new TextEncoder().encode(text).byteLength > maxBodyBytes) {
    throw new Error("too_large");
  }
  return JSON.parse(text);
}

export async function handleShopAccountAction(
  request: Request,
  ports: ShopAccountPorts,
): Promise<Response> {
  const method = request.method.toUpperCase();
  if (method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }
  if (method !== "POST") return refuse(405, "invalid_input");

  const gate = ports.gate(request);
  if (gate === "misconfigured") return refuse(503, "unavailable");
  if (gate === "reject") return refuse(401, "unauthorized");

  const bearer = (request.headers.get("authorization") ?? "").match(
    /^Bearer\s+(\S+)$/i,
  )?.[1];
  if (!bearer) return refuse(401, "unauthorized");

  const media = (request.headers.get("content-type") ?? "").split(";")[0]
    .trim().toLowerCase();
  if (media !== "application/json") return refuse(400, "invalid_input");
  let input: ActionInput | null;
  try {
    input = parseActionInput(await readBody(request));
  } catch {
    return refuse(400, "invalid_input");
  }
  if (input === null) return refuse(400, "invalid_input");

  try {
    const caller = await ports.caller(bearer);
    if (caller === null) return refuse(401, "unauthorized");
    // Not an admin: refused before the password is tried, so the function is
    // no password oracle for shop accounts.
    if (!(await ports.isAdmin(bearer))) return refuse(403, "forbidden");
    const check = await ports.checkPassword(
      caller.userId,
      caller.email,
      input.password,
    );
    if (check === "wrong") return refuse(403, "wrong_password");
    if (check === "throttled") return refuse(429, "throttled");
    if (check !== "ok") return refuse(503, "unavailable");

    const requestId = input.action === "approve"
      ? input.requestId
      : await ports.openAdminRequest(
        caller.userId,
        input.shopId,
        input.kind,
        input.requestKey,
      );
    const run = await ports.run(requestId, caller.userId);
    let left = 0;
    for (const key of run.mediaKeys) {
      let gone = false;
      try {
        gone = await ports.removeObject(key);
      } catch {
        gone = false;
      }
      if (!gone) left += 1;
    }
    if (left > 0) {
      // The rows are gone; the media are not. The same request finishes it.
      return json(202, {
        status: "media_pending",
        request_id: run.requestId,
        kind: run.kind,
        media_left: left,
      });
    }
    await ports.finish(run.requestId);
    return json(200, {
      status: "done",
      request_id: run.requestId,
      kind: run.kind,
      shop_id: run.shopId,
    });
  } catch (error) {
    if (error instanceof DatabaseRefusal) {
      const status = refusalStatus[error.code];
      if (status !== undefined) return refuse(status, error.code);
    }
    return refuse(503, "unavailable");
  }
}
