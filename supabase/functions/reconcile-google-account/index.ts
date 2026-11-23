import { corsHeaders, jsonResponse } from "../_shared/http.ts";

Deno.serve((request: Request): Response => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  return jsonResponse({
    error: {
      code: "deprecated_google_reconciliation",
      message: "Google account eligibility is enforced before user creation.",
    },
  }, 410);
});
