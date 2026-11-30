/** Signed in fine, but the account's users/{uid}.role is not "admin". */
export class NotAdminError extends Error {
  constructor() {
    super('This account does not have admin access.');
    this.name = 'NotAdminError';
  }
}

/** Signed in, but the admin check itself could not be completed (network / rules). */
export class AdminVerificationError extends Error {
  constructor(cause) {
    super('Could not verify admin access. Please try again.');
    this.name = 'AdminVerificationError';
    this.cause = cause;
  }
}
