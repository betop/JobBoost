// Confirm a self-registered account's email address with the token from the sign-up email (public).
// The token is looked up by its sha256 hash and must be unused and unexpired (24 h).
// On success the user is marked email_verified and all of the user's unused confirmation tokens are marked used.
query "auth/verify-email" verb=POST {
  api_group = "auth"

  input {
    text token? filters=trim
  }

  stack {
    precondition ($input.token != null && $input.token != "") {
      error_type = "inputerror"
      error = "This confirmation link is invalid or has expired"
    }

    var $token_hash {
      value = $input.token|sha256
    }

    db.query auth_email_token {
      where = $db.auth_email_token.token_hash == $token_hash && $db.auth_email_token.purpose == "email_verify" && $db.auth_email_token.used_at == null && $db.auth_email_token.expires_at > now
      return = {type: "single"}
    } as $verify_token

    precondition ($verify_token != null) {
      error_type = "inputerror"
      error = "This confirmation link is invalid or has expired"
    }

    db.get users {
      field_name = "id"
      field_value = $verify_token.user_id
    } as $user

    precondition ($user != null) {
      error_type = "inputerror"
      error = "This confirmation link is invalid or has expired"
    }

    var $deleted_flag {
      value = $user|get:"deleted":null
    }

    var $is_deleted {
      value = ($deleted_flag|is_bool) && $deleted_flag == true
    }

    precondition ($is_deleted == false) {
      error_type = "inputerror"
      error = "This confirmation link is invalid or has expired"
    }

    db.edit users {
      field_name = "id"
      field_value = $user.id
      enforce_hidden_fields = false
      data = {email_verified: true, email_verified_at: now, updated_at: now}
    } as $_user_updated

    db.query auth_email_token {
      where = $db.auth_email_token.user_id == $user.id && $db.auth_email_token.purpose == "email_verify" && $db.auth_email_token.used_at == null
      return = {type: "list"}
    } as $open_tokens

    foreach ($open_tokens) {
      each as $t {
        db.edit auth_email_token {
          field_name = "id"
          field_value = $t.id
          enforce_hidden_fields = false
          data = {used_at: now}
        } as $_t_updated
      }
    }
  }

  response = {
    ok     : true
    message: "Your email is confirmed. You can now sign in."
  }
}
