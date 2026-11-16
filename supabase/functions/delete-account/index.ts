import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { authenticatedUserId, enforceRateLimit } from "../_shared/auth.ts";
import { corsHeaders, jsonResponse } from "../_shared/http.ts";

const recentAuthenticationWindowSeconds = 5 * 60;

function isRecentlyAuthenticated(request: Request): boolean {
  const authorization = request.headers.get("authorization");
  if (!authorization?.startsWith("Bearer ")) return false;

  const tokenParts = authorization.slice("Bearer ".length).split(".");
  if (tokenParts.length !== 3) return false;

  try {
    const encodedPayload = tokenParts[1]
      .replaceAll("-", "+")
      .replaceAll("_", "/")
      .padEnd(Math.ceil(tokenParts[1].length / 4) * 4, "=");
    const payload = JSON.parse(atob(encodedPayload)) as Record<string, unknown>;
    const authenticatedAt = payload.auth_time;
    if (
      typeof authenticatedAt !== "number" ||
      !Number.isSafeInteger(authenticatedAt)
    ) {
      return false;
    }

    const now = Math.floor(Date.now() / 1000);
    return authenticatedAt <= now + 60 &&
      now - authenticatedAt <= recentAuthenticationWindowSeconds;
  } catch {
    return false;
  }
}

Deno.serve(async (request: Request): Promise<Response> => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: { code: "method_not_allowed" } }, 405);
  }

  const userId = await authenticatedUserId(request);
  if (userId instanceof Response) return userId;

  const rateLimitResponse = await enforceRateLimit(
    userId,
    "delete-account",
    3,
    3600,
  );
  if (rateLimitResponse) return rateLimitResponse;
  if (!isRecentlyAuthenticated(request)) {
    return jsonResponse(
      { error: { code: "reauthentication_required" } },
      403,
    );
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    console.error("Supabase account deletion environment is not configured.");
    return jsonResponse({ error: { code: "function_not_configured" } }, 503);
  }

  const service = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  try {
    const { data, error } = await service.rpc(
      "submit_account_deletion_request",
      { p_user_id: userId },
    );
    if (error) throw error;
    const deletionRequest = Array.isArray(data) ? data[0] : null;
    if (
      !deletionRequest ||
      typeof deletionRequest.request_id !== "string" ||
      typeof deletionRequest.status !== "string"
    ) {
      throw new Error("Account deletion request was not returned.");
    }
    if (deletionRequest.status === "processing") {
      return jsonResponse(
        { error: { code: "account_deletion_processing" } },
        409,
      );
    }

    return jsonResponse({
      requested: true,
      status: "pending",
      request_id: deletionRequest.request_id,
    }, 202);
  } catch (error) {
    console.error(
      "Account deletion request failed:",
      error instanceof Error ? error.name : "unknown error",
    );
    return jsonResponse(
      { error: { code: "account_deletion_request_failed" } },
      503,
    );
  }
});
