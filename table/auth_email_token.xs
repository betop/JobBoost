// One-time tokens sent by email: password reset links and sign-up email confirmation links.
// purpose: "password_reset" (60 min expiry) or "email_verify" (24 h expiry).
// Only the sha256 hex of the raw token is stored; the raw token exists only in the email link.
// used_at is set when the token is consumed or invalidated by a newer token of the same purpose.
table auth_email_token {
  auth = false

  schema {
    uuid id
    timestamp created_at?=now
    uuid user_id? {
      table = "users"
    }

    text purpose?
    text token_hash?
    timestamp expires_at?
    timestamp? used_at?
    text? requested_ip?
  }

  index = [
    {type: "primary", field: [{name: "id"}]}
    {type: "btree", field: [{name: "created_at", op: "desc"}]}
    {type: "btree", field: [{name: "token_hash"}]}
    {type: "btree", field: [{name: "user_id"}]}
  ]
}
