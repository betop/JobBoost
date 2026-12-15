// Get current authenticated user info
query "auth/me" verb=GET {
  api_group = "auth"
  auth = "users"

  input {
  }

  stack {
    db.get users {
      field_name = "id"
      field_value = $auth.id
    } as $user
  
    // 401 (not 404) so the admin panel signs the session out
    precondition ($user != null && $user.deleted != true) {
      error_type = "unauthorized"
      error = "User not found"
    }

    // Deactivated users lose open sessions; null or missing is_active counts as active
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
      error_type = "unauthorized"
      error = "Account deactivated"
    }
  }

  response = {
    id   : $user.id
    email: $user.email
    name : $user.full_name
    type : $user.type
  }

  guid = "MxtWJ7DyUtu5L5PAZwN6f0c9pb8"
}