// LAB-only replacement. Never use as the final USKOČI Edge implementation.
// It performs no network, database, email, push, AI, or Storage operation.
Deno.serve(() => new Response("USKOCI_LAB_INTEGRATION_DISABLED", {
  status: 410,
  headers: { "content-type": "text/plain; charset=utf-8" },
}));
