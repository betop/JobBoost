// Request a password reset link by email (public).
// Always returns the same generic response so accounts cannot be enumerated.
// Only active, non-deleted admin / super_admin accounts (the ones that can sign in) get an email.
// Token creation, rate limit (3 per user per hour) and sending live in functions/auth/send_email_token.
query "auth/forgot-password" verb=POST {
  api_group = "auth"

  input {
    email email? filters=trim|lower
  }

  stack {
    var $stage {
      value = "lookup"
    }

    try_catch {
      try {
        conditional {
          if ($input.email != null && $input.email != "") {
            db.query users {
              where = $db.users.email == $input.email && ($db.users.deleted == false || $db.users.deleted == null)
              return = {type: "single"}
            } as $user

            conditional {
              if ($user != null) {
                var $is_active_flag {
                  value = $user|get:"is_active":null
                }

                var $is_inactive {
                  value = ($is_active_flag|is_bool) && $is_active_flag == false
                }

                var $can_sign_in {
                  value = $user.type == "admin" || $user.type == "super_admin"
                }

                conditional {
                  if ($is_inactive == false && $can_sign_in) {
                    var.update $stage {
                      value = "send_email_token"
                    }

                    function.run "auth/send_email_token" {
                      input = {user_id: $user.id, email: $user.email, purpose: "password_reset"}
                    } as $send_result

                    var.update $stage {
                      value = "done"
                    }

                    debug.log {
                      value = {stage: "forgot_password", outcome: $send_result|get:"outcome":"unknown"}
                    }
                  }
                }
              }
            }
          }
        }
      }

      catch {
        debug.log {
          value = {stage: $stage, err: "forgot-password failed"}
        }
      }
    }
  }

  response = {
    ok     : true
    message: "If an account exists, a reset link has been sent"
  }
}
