// The caller-key helpers of owner-register/http.ts, copied so this function
// deploys without the registration flow. Keep the two in step.

export type CallerKeys = {
  publishable: readonly string[];
  secret: readonly string[];
};

export function authorizeCaller(
  request: Request,
  keys: CallerKeys,
): "ok" | "reject" | "misconfigured" {
  const publishable = keys.publishable.filter((key) =>
    key.length > 0 && !keys.secret.some((secret) => safeEqual(secret, key))
  );
  if (publishable.length === 0) return "misconfigured";
  const presented = request.headers.get("apikey") ?? "";
  if (presented.length === 0) return "reject";
  if (keys.secret.some((secret) => safeEqual(secret, presented))) {
    return "reject";
  }
  return publishable.some((key) => safeEqual(key, presented)) ? "ok" : "reject";
}

export function loadCallerKeys(
  env: Record<string, string | undefined>,
): CallerKeys | null {
  try {
    const publishable = [
      env.SUPABASE_ANON_KEY,
      env.SUPABASE_PUBLISHABLE_KEY,
      ...namedKeys(env.SUPABASE_PUBLISHABLE_KEYS),
    ].filter((key): key is string => typeof key === "string" && key.length > 0);
    const secret = [
      env.SUPABASE_SERVICE_ROLE_KEY,
      env.SUPABASE_SECRET_KEY,
      ...namedKeys(env.SUPABASE_SECRET_KEYS),
    ].filter((key): key is string => typeof key === "string" && key.length > 0);
    return { publishable, secret };
  } catch {
    return null;
  }
}

export function resolveServerCredentials(
  env: Record<string, string | undefined>,
): {
  url: string;
  serviceKey: string;
  publishableKey: string;
} | null {
  const keys = loadCallerKeys(env);
  if (
    keys === null || env.SUPABASE_URL === undefined ||
    env.SUPABASE_URL.length === 0
  ) {
    return null;
  }
  const publishable = keys.publishable.find((key) =>
    !keys.secret.some((secret) => secret === key)
  );
  const serviceKey = keys.secret[0];
  if (publishable === undefined || serviceKey === undefined) return null;
  return { url: env.SUPABASE_URL, serviceKey, publishableKey: publishable };
}

function namedKeys(raw: string | undefined): string[] {
  if (raw === undefined || raw.trim().length === 0) return [];
  const parsed = JSON.parse(raw) as unknown;
  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error("invalid key set");
  }
  return Object.values(parsed).filter((value): value is string =>
    typeof value === "string" && value.length > 0
  );
}

function safeEqual(left: string, right: string): boolean {
  const a = new TextEncoder().encode(left);
  const b = new TextEncoder().encode(right);
  const length = Math.max(a.length, b.length);
  let diff = a.length ^ b.length;
  for (let i = 0; i < length; i++) diff |= (a[i] ?? 0) ^ (b[i] ?? 0);
  return diff === 0;
}
