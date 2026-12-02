// Set a new password with a one-time reset token from the forgot-password email (public).
// The token is looked up by its sha256 hash and must be unused and unexpired.
// Password rules mirror auth/change-password (required, at least 8 characters).
// On success the token and any other unused reset tokens of the user are marked used.
// A successful reset proves ownership of the email, so an unconfirmed email becomes confirmed.
// Existing auth tokens are not revoked (Xano built-in auth tokens are stateless JWTs).
query "auth/reset-password" verb=POST {
  api_group = "auth"

  input {
    text token? filters=trim
    text new_password?
  }

  stack {
    precondition ($input.token != null && $input.token != "") {
      error_type = "inputerror"
      error = "This reset link is invalid or has expired"
    }

    precondition ($input.new_password != null && $input.new_password != "") {
      error_type = "inputerror"
      error = "New password is required"
    }

    precondition (($input.new_password|strlen) >= 8) {
      error_type = "inputerror"
      error = "New password must be at least 8 characters"
    }

    var $token_hash {
      value = $input.token|sha256
    }

    db.query auth_email_token {
      where = $db.auth_email_token.token_hash == $token_hash && $db.auth_email_token.purpose == "password_reset" && $db.auth_email_token.used_at == null && $db.auth_email_token.expires_at > now
      return = {type: "single"}
    } as $reset_token

    precondition ($reset_token != null) {
      error_type = "inputerror"
      error = "This reset link is invalid or has expired"
    }

    db.get users {
      field_name = "id"
      field_value = $reset_token.user_id
    } as $user

    precondition ($user != null) {
      error_type = "inputerror"
      error = "This reset link is invalid or has expired"
    }

    var $deleted_flag {
      value = $user|get:"deleted":null
    }

    var $is_deleted {
      value = ($deleted_flag|is_bool) && $deleted_flag == true
    }

    var $is_active_flag {
      value = $user|get:"is_active":null
    }

    var $is_inactive {
      value = ($is_active_flag|is_bool) && $is_active_flag == false
    }

    precondition ($is_deleted == false && $is_inactive == false) {
      error_type = "inputerror"
      error = "This reset link is invalid or has expired"
    }

    // Password field: Xano hashes password-type fields on write (same as change-password)
    var $payload {
      value = {password_hash: $input.new_password, updated_at: now}
    }

    var $verified_flag {
      value = $user|get:"email_verified":null
    }

    conditional {
      if (($verified_flag|is_bool) && $verified_flag == false) {
        var.update $payload {
          value = $payload|set:"email_verified":true|set:"email_verified_at":now
        }
      }
    }

    db.patch users {
      field_name = "id"
      field_value = $user.id
      data = $payload
    } as $_user_updated

    // Consume this token and invalidate every other unused reset token of the user
    db.query auth_email_token {
      where = $db.auth_email_token.user_id == $user.id && $db.auth_email_token.purpose == "password_reset" && $db.auth_email_token.used_at == null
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
    message: "Your password has been reset. You can now sign in."
  }
}
