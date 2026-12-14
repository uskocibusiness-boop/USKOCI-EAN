/**
 * Apple has a prepared PKCE/admission client, but its account lifecycle is not
 * qualified yet. The server provider switch alone must not expose that flow.
 * Keep this closed until provider token revocation, the admission SQL candidate,
 * Apple configuration and a real iOS sign-in/delete cycle have been qualified.
 * This is deliberately not an environment flag or a client-controlled override.
 */
export const APPLE_AUTH_RELEASE_READY = false;
