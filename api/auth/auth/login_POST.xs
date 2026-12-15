// Admin login (users table)
// Token expiration: max int (effectively unlimited — ~68 years)
query "auth/login" verb=POST {
  api_group = "auth"

  input {
    email email? filters=trim|lower
    text password?
  }

  stack {
    // Soft-deleted users are ignored (their email may be reused by a new account)
    db.query users {
      where = $db.users.email == $input.email && ($db.users.deleted == false || $db.users.deleted == null)
      return = {type: "single"}
    } as $user
  
    precondition ($user != null) {
      error_type = "accessdenied"
      error = "Invalid email or password"
    }
  
    precondition ($user.type == "admin" || $user.type == "super_admin") {
      error_type = "accessdenied"
      error = "Invalid email or password"
    }
  
    // Sign-ups are approved automatically, so login no longer waits for super admin approval.
    security.check_password {
      text_password = $input.password
      hash_password = $user.password_hash
    } as $pass_ok
  
    precondition ($pass_ok) {
      error_type = "accessdenied"
      error = "Invalid email or password"
    }

    // Checked after the password so a deactivated account does not reveal that it exists
    // Null or missing is_active counts as active (older rows may not have it set)
    // super_admin users are never treated as deactivated (they cannot be deactivated)
    var $user_is_active {
      value = $user|get:"is_active":null
    }

    var $user_type {
      value = $user|get:"type":""
    }

    var $is_deactivated {
      value = $user_type != "super_admin" && ($user_is_active|is_bool) && $user_is_active == false
    }

    precondition (!$is_deactivated) {
      error_type = "accessdenied"
      error = "ACCOUNT_DEACTIVATED: Your account has been deactivated. Contact your administrator."
    }

    // Self-registered accounts must confirm their email first. Only an explicit false blocks;
    // null (existing and admin-created users) counts as verified. Checked after the password so it
    // does not reveal whether an account exists. The UI matches the EMAIL_NOT_VERIFIED prefix.
    var $verified_flag {
      value = $user|get:"email_verified":null
    }

    var $is_unverified {
      value = ($verified_flag|is_bool) && $verified_flag == false
    }

    precondition ($is_unverified == false) {
      error_type = "accessdenied"
      error = "EMAIL_NOT_VERIFIED: Please confirm your email address. Check your inbox or request a new link."
    }
  
    security.create_auth_token {
      table = "users"
      extras = {}
      expiration = 2147483647
      id = $user.id
    } as $authToken
  }

  response = {
    token: $authToken
    admin: ```
      {
        id: $user.id
        email: $user.email
        name: $user.full_name
        type: $user.type
      }
      ```
  }

  guid = "Z22JRJtkF4M_64sRy9XdWqUDtDQ"
}