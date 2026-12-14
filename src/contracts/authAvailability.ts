/** Availability is a public configuration projection, never Auth authority. */
export type AuthAvailability = {
  emailPassword: boolean;
  emailSignup: boolean;
  phoneOtp: boolean;
  /** Offered only when the native client and the server's Google provider are available. */
  google?: boolean;
  /** Requires the qualified Apple account lifecycle as well as provider configuration. */
  apple?: boolean;
  emailConfirmationRequired: boolean;
  // Intersects implemented recovery with an explicitly configured deployment redirect.
  passwordRecovery: boolean;
};

export type AuthAvailabilityPort = {
  read(signal?: AbortSignal): Promise<AuthAvailability>;
};
