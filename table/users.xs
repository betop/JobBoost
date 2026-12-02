// users table — profile_ids is a UUID array (supports multiple profiles per user)\n// is_approved controls admin login access (super_admin bypasses this)\n// created_by tracks which admin created this user\n// assigned_bidder_ids on admin records = bidders assigned to that admin by super_admin
// email_verified: false = self-registered admin who has not confirmed their email yet (login blocked);
// null (existing users, admin-created users) or true = treated as verified
table users {
  auth = true

  schema {
    uuid id
    timestamp created_at?=now
    email email?
    text full_name?
    password password_hash?
    text type?=bidder
    uuid[] profile_ids? {
      table = "profile"
    }
  
    bool is_active?
    bool is_approved?
    timestamp updated_at?
    uuid created_by? {
      table = "users"
    }
  
    uuid[] assigned_bidder_ids? {
      table = "users"
    }
  
    text assigned_ip?
    decimal credit_balance?=0
    decimal? usage_rate?
    bool? deleted?
    int? free_generations_remaining?
    bool? email_verified?
    timestamp? email_verified_at?
  }

  index = [
    {type: "primary", field: [{name: "id"}]}
    {type: "btree", field: [{name: "created_at", op: "desc"}]}
  ]

  guid = "7WA1cgwdPYzkSuSyce8pmFqJkbQ"
}