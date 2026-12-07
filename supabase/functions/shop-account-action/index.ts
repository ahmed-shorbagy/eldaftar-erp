import { createClient } from "@supabase/supabase-js";
import {
  authorizeCaller,
  loadCallerKeys,
  resolveServerCredentials,
} from "./keys.ts";
import { amzDateNow, presign } from "../r2-media/sign.ts";
import {
  DatabaseRefusal,
  handleShopAccountAction,
  type PasswordCheck,
  type ShopAccountPorts,
} from "./handler.ts";

const options = {
  auth: {
    persistSession: false,
    autoRefreshToken: false,
    detectSessionInUrl: false,
  },
  global: {
    fetch: (input: RequestInfo | URL, init?: RequestInit) =>
      fetch(input, {
        ...init,
        signal: init?.signal ?? AbortSignal.timeout(15000),
      }),
  },
};

function refusal(message: string | undefined): DatabaseRefusal {
  return new DatabaseRefusal((message ?? "unavailable").split(":")[0].trim());
}

Deno.serve((request) => {
  const env = Deno.env.toObject();
  const credentials = resolveServerCredentials(env);
  const keys = loadCallerKeys(env);
  const r2 = {
    accessKeyId: env.R2_ACCESS_KEY_ID ?? "",
    secretAccessKey: env.R2_SECRET_ACCESS_KEY ?? "",
    bucket: env.R2_BUCKET ?? "",
    host: env.R2_ENDPOINT_HOST ??
      `${env.R2_ACCOUNT_ID ?? ""}.r2.cloudflarestorage.com`,
    region: env.R2_REGION ?? "auto",
  };
  if (
    !credentials || !keys || keys.publishable.length === 0 ||
    !r2.accessKeyId || !r2.secretAccessKey || !r2.bucket ||
    !env.R2_ACCOUNT_ID
  ) {
    return new Response(JSON.stringify({ code: "unavailable" }), {
      status: 503,
      headers: { "cache-control": "no-store", "content-type": "application/json" },
    });
  }
  const publishable = keys.publishable[0];
  const admin = createClient(credentials.url, credentials.serviceKey, options);
  const asCaller = (token: string) =>
    createClient(credentials.url, publishable, {
      ...options,
      global: { ...options.global, headers: { Authorization: `Bearer ${token}` } },
    });

  const ports: ShopAccountPorts = {
    gate: (incoming) => authorizeCaller(incoming, keys),
    async caller(token) {
      const { data, error } = await asCaller(token).auth.getUser(token);
      const user = data?.user;
      if (error || !user?.id || !user.email) return null;
      return { userId: user.id, email: user.email };
    },
    async isAdmin(token) {
      const { data, error } = await asCaller(token).rpc("is_platform_admin");
      return error == null && data === true;
    },
    async checkPassword(userId, email, password): Promise<PasswordCheck> {
      const response = await fetch(
        `${credentials.url}/auth/v1/token?grant_type=password`,
        {
          method: "POST",
          headers: { apikey: publishable, "content-type": "application/json" },
          body: JSON.stringify({ email, password }),
          signal: AbortSignal.timeout(15000),
        },
      );
      if (response.status === 429) {
        await response.body?.cancel();
        return "throttled";
      }
      if (response.status === 400 || response.status === 401) {
        await response.body?.cancel();
        return "wrong";
      }
      if (response.status !== 200) {
        await response.body?.cancel();
        return "unavailable";
      }
      const body = await response.json() as {
        access_token?: string;
        user?: { id?: string };
      };
      // The proof session is ended at once; only the admin's own counts.
      if (body.access_token) {
        await fetch(`${credentials.url}/auth/v1/logout?scope=local`, {
          method: "POST",
          headers: {
            apikey: publishable,
            authorization: `Bearer ${body.access_token}`,
          },
          signal: AbortSignal.timeout(15000),
        }).then((done) => done.body?.cancel()).catch(() => undefined);
      }
      return body.user?.id === userId ? "ok" : "wrong";
    },
    async openAdminRequest(by, shopId, kind, requestKey) {
      const { data, error } = await admin.rpc(
        "service_open_admin_shop_account_request_v1",
        { p_admin: by, p_shop_id: shopId, p_kind: kind, p_request_key: requestKey },
      );
      if (error || typeof data !== "string") throw refusal(error?.message);
      return data;
    },
    async run(requestId, by) {
      const { data, error } = await admin.rpc(
        "service_run_shop_account_request_v1",
        { p_request_id: requestId, p_admin: by },
      );
      if (error || !data || typeof data !== "object") {
        throw refusal(error?.message);
      }
      const row = data as Record<string, unknown>;
      const mediaKeys = Array.isArray(row.media_keys)
        ? row.media_keys.filter((item): item is string => typeof item === "string")
        : [];
      return {
        requestId: String(row.request_id),
        kind: row.kind === "reset" ? "reset" : "delete",
        shopId: String(row.shop_id),
        mediaKeys,
      };
    },
    async removeObject(objectKey) {
      if (objectKey.startsWith("storage:")) {
        const path = objectKey.slice("storage:".length);
        const slash = path.indexOf("/");
        if (slash <= 0) return false;
        const { error } = await admin.storage
          .from(path.slice(0, slash))
          .remove([path.slice(slash + 1)]);
        return error == null;
      }
      const url = await presign({
        method: "DELETE",
        host: r2.host,
        canonicalUri: `/${r2.bucket}/${objectKey}`,
        region: r2.region,
        service: "s3",
        accessKeyId: r2.accessKeyId,
        secretAccessKey: r2.secretAccessKey,
        amzDate: amzDateNow(new Date()),
        expiresSeconds: 60,
      });
      const response = await fetch(url, {
        method: "DELETE",
        signal: AbortSignal.timeout(15000),
      });
      await response.body?.cancel();
      return response.status === 204 || response.status === 200 ||
        response.status === 404;
    },
    async finish(requestId) {
      const { error } = await admin.rpc(
        "service_finish_shop_account_request_v1",
        { p_request_id: requestId },
      );
      if (error) throw refusal(error.message);
    },
  };

  return handleShopAccountAction(request, ports);
});
