import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
  "Cache-Control": "no-store",
};

function jsonResponse(
  body: Record<string, unknown>,
  status = 200,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: corsHeaders,
  });
}

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(value),
  );

  return Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed." }, 405);
  }

  const authorization = request.headers.get("Authorization");
  const match = authorization?.match(/^Bearer\s+(.+)$/i);

  if (!match) {
    return jsonResponse({ error: "Authentication required." }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return jsonResponse({
      error: "Server configuration is incomplete.",
    }, 500);
  }

  const userClient = createClient(supabaseUrl, anonKey, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
    },
    global: {
      headers: {
        Authorization: `Bearer ${match[1]}`,
      },
    },
  });

  const { data: userData, error: userError } =
    await userClient.auth.getUser();

  if (userError || !userData.user) {
    return jsonResponse({
      error: "Invalid or expired session.",
    }, 401);
  }

  let body: { username?: unknown };

  try {
    body = await request.json();
  } catch {
    return jsonResponse({ error: "Invalid JSON body." }, 400);
  }

  if (
    typeof body.username !== "string" ||
    !body.username.trim() ||
    body.username.trim().length > 64 ||
    /[\u0000-\u001f\u007f]/.test(body.username)
  ) {
    return jsonResponse({
      error: "Enter a valid AniList username.",
    }, 400);
  }

  const username = body.username.trim();

  // Query only public profile fields. No OAuth token is required.
  let apiResponse: Response;

  try {
    apiResponse = await fetch("https://graphql.anilist.co", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Accept": "application/json",
      },
      body: JSON.stringify({
        query: `
          query ($name: String) {
            User(name: $name) {
              id
              name
              about
              siteUrl
            }
          }
        `,
        variables: { name: username },
      }),
      signal: AbortSignal.timeout(15000),
    });
  } catch {
    return jsonResponse({
      error: "AniList could not be reached. Try again later.",
    }, 502);
  }

  if (!apiResponse.ok) {
    return jsonResponse({
      error: "AniList could not verify this profile.",
    }, 502);
  }

  let apiData: unknown;

  try {
    apiData = await apiResponse.json();
  } catch {
    return jsonResponse({
      error: "AniList returned an invalid response.",
    }, 502);
  }

  if (
    apiData === null ||
    typeof apiData !== "object" ||
    Array.isArray(apiData)
  ) {
    return jsonResponse({
      error: "AniList returned invalid profile data.",
    }, 502);
  }

  const root = apiData as Record<string, unknown>;

  if (Array.isArray(root.errors) && root.errors.length > 0) {
    return jsonResponse({
      error: "AniList profile lookup failed.",
    }, 502);
  }

  const data = root.data;

  if (data === null || typeof data !== "object") {
    return jsonResponse({
      error: "AniList profile was not found.",
    }, 404);
  }

  const profile = (data as Record<string, unknown>).User;

  if (profile === null || typeof profile !== "object") {
    return jsonResponse({
      error: "AniList profile was not found.",
    }, 404);
  }

  const user = profile as Record<string, unknown>;
  const providerId = user.id;
  const providerName = user.name;
  const about = user.about;
  const siteUrl = user.siteUrl;

  if (
    typeof providerId !== "number" ||
    !Number.isSafeInteger(providerId) ||
    providerId <= 0 ||
    typeof providerName !== "string" ||
    !providerName.trim() ||
    typeof about !== "string" ||
    typeof siteUrl !== "string"
  ) {
    return jsonResponse({
      error: "AniList profile does not expose a readable bio.",
    }, 400);
  }

  // Require the exact challenge line, not a username-only match.
  const challengeMatch = about.match(
    /^Anime Friends verification: (AFV1_[A-Za-z0-9_-]{32})$/m,
  );

  if (!challengeMatch) {
    return jsonResponse({
      error: "The verification line was not found in that AniList bio.",
    }, 400);
  }

  const codeHash = await sha256(challengeMatch[1]);

  const serviceClient = createClient(
    supabaseUrl,
    serviceRoleKey,
    {
      auth: {
        persistSession: false,
        autoRefreshToken: false,
      },
    },
  );

  // Use AniList's canonical public profile URL.
  let profileUrl: URL;
  try {
    profileUrl = new URL(siteUrl);
  } catch {
    return jsonResponse({
      error: "AniList returned an invalid profile URL.",
    }, 502);
  }

  if (
    profileUrl.protocol !== "https:" ||
    profileUrl.hostname !== "anilist.co" ||
    profileUrl.username ||
    profileUrl.password ||
    !profileUrl.pathname.startsWith("/user/") ||
    profileUrl.search ||
    profileUrl.hash
  ) {
    return jsonResponse({
      error: "AniList returned an unexpected profile URL.",
    }, 502);
  }

  // The database function atomically inserts the identity and
  // consumes the challenge. A failed insert rolls back both.
  const { error: linkError } = await serviceClient.rpc(
    "complete_anilist_profile_verification",
    {
      p_user_id: userData.user.id,
      p_code_hash: codeHash,
      p_provider_user_id: String(providerId),
      p_provider_username: providerName,
      p_profile_url: profileUrl.toString(),
    },
  );

  if (linkError) {
    return jsonResponse({
      error: "Verification could not be completed. The account may already be linked, or the challenge may have expired.",
    }, 409);
  }

  return jsonResponse({
    success: true,
    provider: "anilist",
    username: providerName,
    provider_user_id: String(providerId),
  });
});
