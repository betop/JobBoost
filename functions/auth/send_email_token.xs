// Issues a one-time email token (password reset or email confirmation) and emails the link via Resend.
// Used by auth/forgot-password, auth/register and auth/resend-verification.
//
// - Rate limit: at most 3 tokens per user and purpose per rolling hour; beyond that nothing is created or sent.
// - Token: 32 random bytes as hex (64 chars, URL-safe). Only its sha256 hex is stored in auth_email_token.
// - Older unused tokens of the same user and purpose are invalidated (used_at = now) before the new one is stored.
// - Email send problems (missing RESEND_API_KEY, provider error) are logged and swallowed.
// - The raw token is never returned and never logged. The response only says what happened.
function "auth/send_email_token" {
  description = "Create a hashed one-time token for a user and email the link (password_reset or email_verify)"

  input {
    uuid user_id
    text email
    text purpose
  }

  stack {
    var $stage {
      value = "init"
    }

    var $outcome {
      value = "pending"
    }

    precondition ($input.purpose == "password_reset" || $input.purpose == "email_verify") {
      error_type = "inputerror"
      error = "Unknown token purpose"
    }

    // Purpose-specific settings
    var $ttl_secs {
      value = 3600
    }

    var $link_path {
      value = "/reset-password?token="
    }

    var $subject {
      value = "Reset your SwiftCV password"
    }

    conditional {
      if ($input.purpose == "email_verify") {
        var.update $ttl_secs {
          value = 86400
        }

        var.update $link_path {
          value = "/verify-email?token="
        }

        var.update $subject {
          value = "Confirm your SwiftCV email"
        }
      }
    }

    var.update $stage {
      value = "rate_limit"
    }

    var $window_start {
      value = now|transform_timestamp:"-1 hour":"UTC"
    }

    db.query auth_email_token {
      where = $db.auth_email_token.user_id == $input.user_id && $db.auth_email_token.purpose == $input.purpose && $db.auth_email_token.created_at >= $window_start
      return = {type: "count"}
    } as $recent_count

    conditional {
      if ($recent_count >= 3) {
        var.update $outcome {
          value = "rate_limited"
        }

        debug.log {
          value = {stage: "rate_limited", purpose: $input.purpose, user_id: $input.user_id}
        }
      }

      else {
        var.update $stage {
          value = "token"
        }

        security.random_bytes {
          length = 32
        } as $random

        var $raw_token {
          value = $random|bin2hex
        }

        precondition (($raw_token|strlen) >= 64) {
          error_type = "standard"
          error = "Could not generate a secure token"
        }

        var $token_hash {
          value = $raw_token|sha256
        }

        var.update $stage {
          value = "invalidate_old"
        }

        db.query auth_email_token {
          where = $db.auth_email_token.user_id == $input.user_id && $db.auth_email_token.purpose == $input.purpose && $db.auth_email_token.used_at == null
          return = {type: "list"}
        } as $old_tokens

        foreach ($old_tokens) {
          each as $old {
            db.edit auth_email_token {
              field_name = "id"
              field_value = $old.id
              enforce_hidden_fields = false
              data = {used_at: now}
            } as $_old_updated
          }
        }

        var.update $stage {
          value = "store"
        }

        function.run "security/get_client_ip" {
          input = {}
        } as $client_ip

        security.create_uuid as $token_id

        db.add auth_email_token {
          enforce_hidden_fields = false
          data = {
            id          : $token_id
            created_at  : now
            user_id     : $input.user_id
            purpose     : $input.purpose
            token_hash  : $token_hash
            expires_at  : now|add_secs_to_timestamp:$ttl_secs
            used_at     : null
            requested_ip: $client_ip
          }
        } as $_stored

        var.update $stage {
          value = "compose"
        }

        var $base_url {
          value = $env.ADMIN_PANEL_BASEURL|first_notempty:"https://hhq.vfprints.store"
        }

        var $link {
          value = $base_url ~ $link_path ~ $raw_token
        }

        var $body {
          value = "Hi,\n\nWe received a request to reset the password for your SwiftCV account. Open this link to choose a new password:\n\n" ~ $link ~ "\n\nThis link expires in 1 hour and can be used once.\n\nIf you did not request a password reset, you can ignore this email. Your password will not change.\n\nSwiftCV"
        }

        conditional {
          if ($input.purpose == "email_verify") {
            var.update $body {
              value = "Hi,\n\nThanks for creating a SwiftCV account. Open this link to confirm your email address:\n\n" ~ $link ~ "\n\nThis link expires in 24 hours. You can sign in once your email is confirmed.\n\nIf you did not create an account, you can ignore this email.\n\nSwiftCV"
            }
          }
        }

        var $api_key {
          value = $env.RESEND_API_KEY|first_notnull:""
        }

        var $from_address {
          value = $env.RESEND_FROM|first_notempty:"onboarding@resend.dev"
        }

        conditional {
          if ($api_key == "") {
            var.update $outcome {
              value = "no_api_key"
            }

            debug.log {
              value = {stage: "send_skipped_no_api_key", purpose: $input.purpose, user_id: $input.user_id}
            }
          }

          else {
            var.update $stage {
              value = "send"
            }

            try_catch {
              try {
                util.send_email {
                  service_provider = "resend"
                  api_key = $api_key
                  to = $input.email
                  from = $from_address
                  subject = $subject
                  message = $body
                } as $_send_result

                var.update $outcome {
                  value = "sent"
                }
              }

              catch {
                var.update $outcome {
                  value = "send_failed"
                }

                debug.log {
                  value = {stage: "send_failed", purpose: $input.purpose, user_id: $input.user_id}
                }
              }
            }
          }
        }
      }
    }
  }

  response = {outcome: $outcome, stage: $stage}
}
