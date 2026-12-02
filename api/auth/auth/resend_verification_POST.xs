// Send a new email confirmation link (public).
// Always returns the same generic response so accounts cannot be enumerated.
// Only active, non-deleted users whose email_verified is explicitly false get an email.
// Rate limit (3 per user per hour) and token handling live in functions/auth/send_email_token.
query "auth/resend-verification" verb=POST {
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

                var $verified_flag {
                  value = $user|get:"email_verified":null
                }

                var $is_unverified {
                  value = ($verified_flag|is_bool) && $verified_flag == false
                }

                conditional {
                  if ($is_inactive == false && $is_unverified) {
                    var.update $stage {
                      value = "send_email_token"
                    }

                    function.run "auth/send_email_token" {
                      input = {user_id: $user.id, email: $user.email, purpose: "email_verify"}
                    } as $send_result

                    var.update $stage {
                      value = "done"
                    }

                    debug.log {
                      value = {stage: "resend_verification", outcome: $send_result|get:"outcome":"unknown"}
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
          value = {stage: $stage, err: "resend-verification failed"}
        }
      }
    }
  }

  response = {
    ok     : true
    message: "If an account needs confirmation, a new link has been sent"
  }
}
