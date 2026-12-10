// Create profile with nested education + work.
// Every new profile is approved at creation regardless of the creator role (admin, super_admin, bidder).
// Super admins can still revoke/approve later via profiles/{id}/approve.
query profiles verb=POST {
  api_group = "profiles"
  auth = "users"

  input {
    text full_name?
    text tag? filters=trim {
      description = "Admin-only label (max 40 chars) to tell same-name profiles apart; never used in resumes"
    }

    email email? filters=trim|lower
    text phone?
    text location?
    text linkedin?
    text github?
    text job_category?
    json education
    json certifications?
    json work_experience
    bool include_key_projects?
    bool include_certifications?
    bool include_achievements?
    int key_projects_count? {
      description = "Exact number of AI-generated key/portfolio projects (0-10); 0 = default (AI decides)"
    }
    int certifications_count? {
      description = "Exact number of AI-proposed certifications (0-10); 0 = default; ignored when manual certifications exist"
    }
    int leadership_count? {
      description = "Exact number of AI-generated leadership/entrepreneurial items (0-10); 0 = default (AI decides)"
    }
    bool use_legacy_api?
    bool block_lead_roles?
    bool check_duplicate_url?
    bool tailor_job_title?
    text allowed_languages?
    json resume_sections? {
      description = "Flat object of booleans for resume section/item visibility (null = defaults)"
    }
    text spoken_languages? {
      description = "Comma-separated spoken languages"
    }
    int resume_template? {
      description = "Resume template id; defaults to 11"
    }
    text ai_model? {
      description = "Claude model used to generate for this profile (claude-haiku-4-5 | claude-haiku-5-5); default Haiku 4.5"
    }
    text default_compensation?
    uuid billing_admin_id?
  }

  stack {
    // Fetch auth user to determine approval status
    db.get users {
      field_name = "id"
      field_value = $auth.id
    } as $auth_user
  
    // All new profiles are approved at creation
    var $auto_approved {
      value = true
    }
  
    // Billing admin: admin -> self; bidder -> creating admin; super_admin -> must pick an active admin
    var $billing_admin_id {
      value = null
    }
  
    conditional {
      if ($auth_user.type == "admin") {
        var.update $billing_admin_id {
          value = $auth_user.id
        }
      }
    
      elseif ($auth_user.type == "super_admin") {
        precondition ($input.billing_admin_id != null) {
          error_type = "badrequest"
          error = "billing_admin_id is required"
        }
      
        db.get users {
          field_name = "id"
          field_value = $input.billing_admin_id
        } as $chosen_admin
      
        precondition ($chosen_admin != null && $chosen_admin.type == "admin" && $chosen_admin.is_active == true) {
          error_type = "badrequest"
          error = "billing_admin_id must be an active admin"
        }
      
        var.update $billing_admin_id {
          value = $chosen_admin.id
        }
      }
    
      else {
        conditional {
          if ($auth_user.created_by != null) {
            db.get users {
              field_name = "id"
              field_value = $auth_user.created_by
            } as $creator_admin
          
            conditional {
              if ($creator_admin != null && $creator_admin.type == "admin") {
                var.update $billing_admin_id {
                  value = $creator_admin.id
                }
              }
            }
          }
        }
      }
    }
  
    // Resume template: default 11; non-super-admins may only pick templates the super admin left visible
    var $resume_template {
      value = 11
    }

    conditional {
      if ($input.resume_template != null) {
        conditional {
          if ($auth_user.type != "super_admin") {
            db.get template_visibility {
              field_name = "id"
              field_value = 1
            } as $cfg

            conditional {
              if ($cfg != null && $cfg.admin_visible_template_ids != null && $cfg.admin_visible_template_ids != "") {
                var $template_allowed {
                  value = false
                }

                foreach (($cfg.admin_visible_template_ids|split:",")) {
                  each as $tid {
                    conditional {
                      if (($tid|trim) != "" && $input.resume_template == ($tid|trim|to_int)) {
                        var.update $template_allowed {
                          value = true
                        }
                      }
                    }
                  }
                }

                precondition ($template_allowed) {
                  error_type = "accessdenied"
                  error = "Selected template is hidden by super admin"
                }
              }
            }
          }
        }

        var.update $resume_template {
          value = $input.resume_template
        }
      }
    }

    // Section visibility: store only a real object; anything else stays null (= defaults)
    var $resume_sections_encoded {
      value = $input.resume_sections|json_encode
    }

    var $resume_sections {
      value = null
    }

    conditional {
      if ($resume_sections_encoded != "" && $resume_sections_encoded != "null") {
        var.update $resume_sections {
          value = $input.resume_sections
        }
      }
    }

    // Admin-only tag: trimmed by the input filter; empty -> null; max 40 chars
    var $tag {
      value = null
    }

    conditional {
      if ($input.tag != null && $input.tag != "") {
        precondition (($input.tag|strlen) <= 40) {
          error_type = "inputerror"
          error = "Tag must be 40 characters or fewer"
        }

        var.update $tag {
          value = $input.tag
        }
      }
    }

    // Per-section AI item counts: 0..10 (0 / null = default, AI decides)
    precondition ($input.key_projects_count == null || ($input.key_projects_count >= 0 && $input.key_projects_count <= 10)) {
      error_type = "inputerror"
      error = "key_projects_count must be between 0 and 10"
    }

    precondition ($input.certifications_count == null || ($input.certifications_count >= 0 && $input.certifications_count <= 10)) {
      error_type = "inputerror"
      error = "certifications_count must be between 0 and 10"
    }

    precondition ($input.leadership_count == null || ($input.leadership_count >= 0 && $input.leadership_count <= 10)) {
      error_type = "inputerror"
      error = "leadership_count must be between 0 and 10"
    }

    // Validate the chosen model (unknown / retired -> Haiku 4.5)
    function.run "ai/resolve_model" {
      input = {ai_model: $input.ai_model}
    } as $profile_ai_model

    db.add profile {
      data = {
        created_at            : now
        full_name             : $input.full_name
        tag                   : $tag
        email                 : $input.email
        phone_number          : $input.phone
        location              : $input.location
        linkedin_url          : $input.linkedin
        github_url            : $input.github
        job_category          : $input.job_category
        updated_at            : now
        created_by            : $auth.id
        billing_admin_id      : $billing_admin_id
        is_approved           : $auto_approved
        include_key_projects  : ($input.include_key_projects|json_encode) != "" ? $input.include_key_projects : true
        include_certifications: ($input.include_certifications|json_encode) != "" ? $input.include_certifications : true
        include_achievements  : ($input.include_achievements|json_encode) != "" ? $input.include_achievements : true
        key_projects_count    : $input.key_projects_count
        certifications_count  : $input.certifications_count
        leadership_count      : $input.leadership_count
        use_legacy_api        : ($input.use_legacy_api|json_encode) != "" ? $input.use_legacy_api : false
        block_lead_roles      : ($input.block_lead_roles|json_encode) != "" ? $input.block_lead_roles : false
        check_duplicate_url   : ($input.check_duplicate_url|json_encode) != "" ? $input.check_duplicate_url : true
        ai_model              : $profile_ai_model
        tailor_job_title      : ($input.tailor_job_title|json_encode) != "" ? $input.tailor_job_title : true
        allowed_languages     : ($input.allowed_languages != null && $input.allowed_languages != "") ? $input.allowed_languages : "English"
        default_compensation  : $input.default_compensation
        resume_template       : $resume_template
        resume_sections       : $resume_sections
        spoken_languages      : $input.spoken_languages
      }
    } as $p
  
    // Auto-allowlist the profile email for Mail Triage (never fails profile creation)
    conditional {
      if ($p.email != null && $p.email != "") {
        try_catch {
          try {
            function.run "mail_triage/ensure_allowlisted" {
              input = {email: $p.email, notes: "Auto-added from profile " ~ ($p.full_name|first_notnull:"")}
            } as $allowlisted
          }
          catch {
            debug.log {
              value = "ensure_allowlisted failed for new profile " ~ $p.id
            }
          }
        }
      }
    }
  
    // Admin creators get the new profile in their own users.profile_ids (never fails profile creation)
    conditional {
      if ($auth_user.type == "admin") {
        try_catch {
          try {
            function.run "profiles/assign_profile_to_user" {
              input = {user_id: $auth_user.id, profile_id: $p.id}
            } as $assigned
          }
          catch {
            debug.log {
              value = "assign_profile_to_user failed for new profile " ~ $p.id
            }
          }
        }
      }
    }
  
    conditional {
      if ($input.certifications != null) {
        foreach ($input.certifications) {
          each as $cert {
            db.add certification {
              data = {
                created_at : now
                profile_id : $p.id
                name       : ($cert|get:"name")
                issuer     : ($cert|get:"issuer")
                issued_date: ($cert|get:"date")
                url        : ($cert|get:"url")
                updated_at : now
              }
            } as $new_cert
          }
        }
      }
    }

    foreach ($input.education) {
      each as $e {
        db.add education {
          data = {
            created_at     : now
            profile_id     : $p.id
            university_name: $e.university
            degree_title   : $e.degree
            field_of_study : $e.field_of_study
            start_date     : $e.start_date
            end_date       : $e.end_date
            location       : $e.location
            updated_at     : now
          }
        } as $new_education
      }
    }
  
    foreach ($input.work_experience) {
      each as $w {
        db.add work_experience {
          data = {
            created_at     : now
            profile_id     : $p.id
            job_title      : $w.job_title
            company_name   : $w.company
            employment_type: $w.employment_type
            location       : $w.location
            start_date     : $w.start_date
            end_date       : $w.end_date
            is_current     : $w.is_current
            updated_at     : now
          }
        } as $new_work
      }
    }
  
    db.query education {
      where = $db.education.profile_id == $p.id
      sort = {education.start_date: "desc"}
      return = {type: "list"}
    } as $education
  
    db.query work_experience {
      where = $db.work_experience.profile_id == $p.id
      sort = {work_experience.start_date: "desc"}
      return = {type: "list"}
    } as $work
  
    var $education_out {
      value = []
    }
  
    foreach ($education) {
      each as $ed {
        array.push $education_out {
          value = {
            id            : $ed.id
            university    : $ed.university_name
            degree        : $ed.degree_title
            field_of_study: $ed.field_of_study
            start_date    : $ed.start_date
            end_date      : $ed.end_date
            location      : $ed.location
          }
        }
      }
    }
  
    var $work_out {
      value = []
    }
  
    foreach ($work) {
      each as $wk {
        array.push $work_out {
          value = {
            id             : $wk.id
            job_title      : $wk.job_title
            company        : $wk.company_name
            employment_type: $wk.employment_type
            location       : $wk.location
            start_date     : $wk.start_date
            end_date       : $wk.end_date
            is_current     : $wk.is_current
          }
        }
      }
    }
  
    var $profile_out {
      value = {
        id             : $p.id
        full_name      : $p.full_name
        tag            : $p.tag
        email          : $p.email
        phone          : $p.phone_number
        location       : $p.location
        linkedin       : $p.linkedin_url
        github         : $p.github_url
        created_at     : $p.created_at
        resume_template: $p.resume_template
        resume_sections: $p.resume_sections
        spoken_languages: $p.spoken_languages
        key_projects_count  : $p|get:"key_projects_count":null
        certifications_count: $p|get:"certifications_count":null
        leadership_count    : $p|get:"leadership_count":null
        billing_admin_id: $p.billing_admin_id
        education      : $education_out
        work_experience: $work_out
      }
    }
  }

  response = $profile_out
  guid = "Hjh5e43yo7yzrWtXpNsKaSUPsfg"
}