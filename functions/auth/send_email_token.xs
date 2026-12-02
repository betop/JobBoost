// Issues a one-time email token (password reset or email confirmation) and emails the link via Resend.
// The email is sent as HTML (with a plain-text fallback) through the Resend REST API (POST /emails).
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

    // HTML email copy (defaults are for password_reset)
    var $preheader {
      value = "Use this link to reset your SwiftCV password. It expires in 1 hour."
    }

    var $heading {
      value = "Reset your password"
    }

    var $intro {
      value = "We received a request to reset the password for your SwiftCV account. Click the button below to choose a new password."
    }

    var $button_label {
      value = "Reset password"
    }

    var $expiry_note {
      value = "This link expires in 1 hour and can only be used once."
    }

    var $security_note {
      value = "If you didn't request a password reset, you can safely ignore this email — your password won't change."
    }

    conditional {
      if ($input.purpose == "email_verify") {
        var.update $ttl_secs {
          value = 86400
        }

        var.update $preheader {
          value = "Confirm your email address to finish setting up your SwiftCV account."
        }

        var.update $heading {
          value = "Confirm your email address"
        }

        var.update $intro {
          value = "Thanks for creating a SwiftCV account! Please confirm your email address by clicking the button below. You can sign in once your email is confirmed."
        }

        var.update $button_label {
          value = "Confirm email"
        }

        var.update $expiry_note {
          value = "This link expires in 24 hours."
        }

        var.update $security_note {
          value = "If you didn't create a SwiftCV account, you can ignore this email."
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

        // Shared HTML template, built in parts for readability
        var $font {
          value = "font-family:-apple-system,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;"
        }

        var $html_head {
          value = "<!DOCTYPE html><html lang='en'><head><meta charset='UTF-8'><meta name='viewport' content='width=device-width, initial-scale=1.0'><title>" ~ $subject ~ "</title></head>" ~ "<body style='margin:0;padding:0;background-color:#f4f6fb;'>" ~ "<span style='display:none;font-size:1px;color:#f4f6fb;line-height:1px;max-height:0;max-width:0;opacity:0;overflow:hidden;'>" ~ $preheader ~ "</span>"
        }

        var $html_wrap_open {
          value = "<table role='presentation' width='100%' cellpadding='0' cellspacing='0' border='0' style='background-color:#f4f6fb;'><tr><td align='center' style='padding:32px 16px;'>" ~ "<table role='presentation' width='100%' cellpadding='0' cellspacing='0' border='0' style='max-width:600px;width:100%;'>"
        }

        var $html_card_open {
          value = "<tr><td style='background-color:#ffffff;border:1px solid #e5e9f2;border-radius:8px;padding:32px 40px;" ~ $font ~ "'>"
        }

        var $html_wordmark {
          value = "<div style='" ~ $font ~ "font-size:22px;font-weight:bold;color:#1565c0;margin:0 0 28px 0;'>SwiftCV</div>"
        }

        var $html_heading {
          value = "<h1 style='" ~ $font ~ "font-size:22px;line-height:30px;font-weight:bold;color:#1a1a1a;margin:0 0 16px 0;'>" ~ $heading ~ "</h1>" ~ "<p style='" ~ $font ~ "font-size:16px;line-height:24px;color:#424242;margin:0 0 28px 0;'>" ~ $intro ~ "</p>"
        }

        var $html_button {
          value = "<table role='presentation' cellpadding='0' cellspacing='0' border='0' style='margin:0 0 24px 0;'><tr>" ~ "<td align='center' bgcolor='#1565c0' style='background-color:#1565c0;border-radius:6px;'>" ~ "<a href='" ~ $link ~ "' target='_blank' style='display:inline-block;padding:14px 28px;" ~ $font ~ "font-size:16px;font-weight:bold;color:#ffffff;text-decoration:none;border-radius:6px;'>" ~ $button_label ~ "</a>" ~ "</td></tr></table>"
        }

        var $html_link_fallback {
          value = "<p style='" ~ $font ~ "font-size:13px;line-height:20px;color:#757575;margin:0 0 16px 0;'>" ~ $expiry_note ~ "</p>" ~ "<p style='" ~ $font ~ "font-size:13px;line-height:20px;color:#757575;margin:0 0 6px 0;'>Button not working? Copy and paste this link into your browser:</p>" ~ "<p style='" ~ $font ~ "font-size:13px;line-height:20px;color:#1565c0;margin:0 0 24px 0;word-break:break-all;'>" ~ $link ~ "</p>"
        }

        var $html_security {
          value = "<table role='presentation' width='100%' cellpadding='0' cellspacing='0' border='0'><tr><td style='border-top:1px solid #e5e9f2;font-size:0;line-height:0;height:1px;'>&nbsp;</td></tr></table>" ~ "<p style='" ~ $font ~ "font-size:13px;line-height:20px;color:#757575;margin:20px 0 0 0;'>" ~ $security_note ~ "</p>"
        }

        var $html_card_close {
          value = "</td></tr>"
        }

        var $html_footer {
          value = "<tr><td align='center' style='padding:20px 16px 0 16px;" ~ $font ~ "font-size:12px;line-height:18px;color:#9e9e9e;'>&copy; SwiftCV &middot; This is an automated message, please don't reply.</td></tr>"
        }

        var $html_wrap_close {
          value = "</table></td></tr></table></body></html>"
        }

        var $html {
          value = $html_head ~ $html_wrap_open ~ $html_card_open ~ $html_wordmark ~ $html_heading ~ $html_button ~ $html_link_fallback ~ $html_security ~ $html_card_close ~ $html_footer ~ $html_wrap_close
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
                api.request {
                  url = "https://api.resend.com/emails"
                  method = "POST"
                  params = {
                    from   : $from_address
                    to     : [$input.email]
                    subject: $subject
                    html   : $html
                    text   : $body
                  }

                  headers = [
                    "Authorization: Bearer " ~ $api_key
                    "Content-Type: application/json"
                  ]

                  timeout = 20
                } as $send_result

                var $send_status {
                  value = $send_result|get:"response.status":0
                }

                conditional {
                  if ($send_status == 200 || $send_status == 201) {
                    var.update $outcome {
                      value = "sent"
                    }
                  }

                  else {
                    var.update $outcome {
                      value = "send_failed"
                    }

                    var $send_body {
                      value = $send_result|get:"response.result":null
                    }

                    var $send_error {
                      value = "unknown error"
                    }

                    conditional {
                      if (($send_body|is_object) == true) {
                        var $error_name {
                          value = $send_body|get:"name":"unknown error"
                        }

                        var.update $send_error {
                          value = $send_body|get:"message":$error_name
                        }
                      }
                    }

                    debug.log {
                      value = {stage: "send_failed", purpose: $input.purpose, user_id: $input.user_id, status: $send_status, error: $send_error}
                    }
                  }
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
  guid = "4-qb8JodxzicpM3DKgcaWgS40Hw"
}
