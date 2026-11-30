mock_provider "aws" {
  override_during = plan

  mock_resource "aws_identitystore_user" {
    defaults = {
      id          = "d-0123456789/90676d2e5d-11111111-2222-3333-4444-555555555555"
      user_id     = "90676d2e5d-11111111-2222-3333-4444-555555555555"
      region      = "us-east-1"
      user_status = "ENABLED"
    }
  }

  mock_resource "aws_ssoadmin_permission_set" {
    defaults = {
      arn          = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-0123456789abcdef"
      id           = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-0123456789abcdef,arn:aws:sso:::instance/ssoins-0123456789abcdef"
      region       = "us-east-1"
      created_date = "2026-01-01T00:00:00Z"
    }
  }
}

override_resource {
  override_during = plan
  target          = aws_identitystore_user.this["bob"]
  values = {
    id          = "d-0123456789/bbbbbbbbbb-11111111-2222-3333-4444-555555555555"
    user_id     = "bbbbbbbbbb-11111111-2222-3333-4444-555555555555"
    region      = "us-east-1"
    user_status = "ENABLED"
  }
}

override_resource {
  override_during = plan
  target          = aws_ssoadmin_permission_set.this["read_only"]
  values = {
    id           = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-fedcba9876543210,arn:aws:sso:::instance/ssoins-0123456789abcdef"
    arn          = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-fedcba9876543210"
    region       = "us-east-1"
    created_date = "2026-01-01T00:00:00Z"
  }
}

override_data {
  override_during = plan
  target          = data.aws_iam_roles.provisioned["administrator"]
  values = {
    arns  = ["arn:aws:iam::111111111111:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AdministratorAccess_0123456789abcdef"]
    names = ["AWSReservedSSO_AdministratorAccess_0123456789abcdef"]
  }
}

override_data {
  override_during = plan
  target          = data.aws_iam_roles.provisioned["read_only"]
  values = {
    arns  = ["arn:aws:iam::111111111111:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_ReadOnlyAccess_0123456789abcdef"]
    names = ["AWSReservedSSO_ReadOnlyAccess_0123456789abcdef"]
  }
}

variables {
  instance_arn      = "arn:aws:sso:::instance/ssoins-0123456789abcdef"
  identity_store_id = "d-0123456789"

  users = {
    alice = {
      given_name  = "Alice"
      family_name = "Example"
      email       = "alice@example.com"
    }
    bob = {
      given_name   = "Bob"
      family_name  = "Example"
      email        = "bob@example.com"
      display_name = "Bob E."
    }
  }

  permission_sets = {
    administrator = {
      name                = "AdministratorAccess"
      description         = "Administrator access"
      managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"]
    }
    read_only = {
      name                = "ReadOnlyAccess"
      session_duration    = "PT8H"
      managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
      inline_policy       = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  assignments = [
    { user = "alice", permission_set = "administrator", account_id = "111111111111" },
    { user = "alice", permission_set = "read_only", account_id = "222222222222" },
    { user = "bob", permission_set = "read_only", account_id = "222222222222" },
  ]
}

run "two_users_two_sets_assignments_across_accounts" {
  command = plan

  assert {
    condition = toset(keys(aws_ssoadmin_account_assignment.this)) == toset([
      "alice|administrator|111111111111",
      "alice|read_only|222222222222",
      "bob|read_only|222222222222",
    ])
    error_message = "assignments must be keyed user|set|account"
  }

  assert {
    condition = alltrue([
      for k, a in aws_ssoadmin_account_assignment.this :
      a.principal_id == aws_identitystore_user.this[split("|", k)[0]].user_id &&
      a.permission_set_arn == aws_ssoadmin_permission_set.this[split("|", k)[1]].arn &&
      a.principal_type == "USER" && a.target_type == "AWS_ACCOUNT" && a.target_id == split("|", k)[2]
    ])
    error_message = "each assignment must target its user and account"
  }

  assert {
    condition     = aws_ssoadmin_account_assignment.this["bob|read_only|222222222222"].principal_id == "bbbbbbbbbb-11111111-2222-3333-4444-555555555555" && aws_ssoadmin_account_assignment.this["alice|read_only|222222222222"].principal_id == "90676d2e5d-11111111-2222-3333-4444-555555555555"
    error_message = "each assignment must carry its own user's ID"
  }

  assert {
    condition     = aws_ssoadmin_account_assignment.this["bob|read_only|222222222222"].permission_set_arn == "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-fedcba9876543210" && aws_ssoadmin_account_assignment.this["alice|administrator|111111111111"].permission_set_arn == "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-0123456789abcdef"
    error_message = "each assignment must carry its own permission set's ARN"
  }

  assert {
    condition     = toset(keys(aws_identitystore_user.this)) == toset(["alice", "bob"]) && aws_identitystore_user.this["alice"].user_name == "alice"
    error_message = "users are keyed and named by their user name"
  }

  assert {
    condition     = aws_identitystore_user.this["alice"].display_name == "Alice Example" && aws_identitystore_user.this["bob"].display_name == "Bob E."
    error_message = "display name defaults to given and family name"
  }

  assert {
    condition     = aws_identitystore_user.this["bob"].emails[0].value == "bob@example.com" && aws_identitystore_user.this["bob"].emails[0].primary == true
    error_message = "the email must be primary"
  }
}

run "each_set_takes_its_name_duration_and_policies" {
  command = plan

  assert {
    condition     = aws_ssoadmin_permission_set.this["read_only"].name == "ReadOnlyAccess" && aws_ssoadmin_permission_set.this["read_only"].session_duration == "PT8H"
    error_message = "read_only must take its name and duration"
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["administrator"].session_duration == "PT1H" && aws_ssoadmin_permission_set.this["administrator"].name == "AdministratorAccess"
    error_message = "administrator must default to one hour"
  }

  assert {
    condition = toset(keys(aws_ssoadmin_managed_policy_attachment.this)) == toset([
      "administrator|arn:aws:iam::aws:policy/AdministratorAccess",
      "read_only|arn:aws:iam::aws:policy/ReadOnlyAccess",
    ])
    error_message = "attachments must be keyed set|policy ARN"
  }

  assert {
    condition = alltrue([
      for k, a in aws_ssoadmin_managed_policy_attachment.this :
      a.permission_set_arn == aws_ssoadmin_permission_set.this[split("|", k)[0]].arn &&
      a.managed_policy_arn == join("|", slice(split("|", k), 1, length(split("|", k))))
    ]) && aws_ssoadmin_managed_policy_attachment.this["read_only|arn:aws:iam::aws:policy/ReadOnlyAccess"].permission_set_arn == "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-fedcba9876543210"
    error_message = "each attachment must target its own set and policy"
  }

  assert {
    condition     = aws_ssoadmin_permission_set.this["read_only"].tags == tomap({ Component = "identity-center-access" })
    error_message = "permission sets must carry the Component tag"
  }
}

run "inline_policy_only_where_given" {
  command = plan

  assert {
    condition     = keys(aws_ssoadmin_permission_set_inline_policy.this) == ["read_only"]
    error_message = "only read_only has an inline policy"
  }

  assert {
    condition     = aws_ssoadmin_permission_set_inline_policy.this["read_only"].permission_set_arn == "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-fedcba9876543210" && aws_ssoadmin_permission_set_inline_policy.this["read_only"].inline_policy == var.permission_sets["read_only"].inline_policy
    error_message = "the inline policy must target read_only's set and carry its policy"
  }
}

run "outputs" {
  # Applied against the mock provider (no credentials): the role lookup waits on
  # the assignments, so its result is unknown in a plan.
  command = apply

  assert {
    condition     = output.role_arns["administrator"] == "arn:aws:iam::111111111111:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AdministratorAccess_0123456789abcdef"
    error_message = "role_arns must expose the looked-up role"
  }

  assert {
    condition     = output.role_name_patterns["read_only"] == "^AWSReservedSSO_ReadOnlyAccess_[0-9a-f]+$"
    error_message = "role_name_patterns must match the set's role"
  }

  assert {
    condition = alltrue([
      for k, r in data.aws_iam_roles.provisioned : r.path_prefix == "/aws-reserved/sso.amazonaws.com/"
    ]) && data.aws_iam_roles.provisioned["read_only"].name_regex == "^AWSReservedSSO_ReadOnlyAccess_[0-9a-f]+$" && data.aws_iam_roles.provisioned["administrator"].name_regex == "^AWSReservedSSO_AdministratorAccess_[0-9a-f]+$"
    error_message = "each role lookup must match its own set's role under the reserved path"
  }

  assert {
    condition     = output.role_path_prefix == "/aws-reserved/sso.amazonaws.com/"
    error_message = "role_path_prefix must be Identity Center's reserved path"
  }

  assert {
    condition     = toset(keys(output.user_ids)) == toset(["alice", "bob"])
    error_message = "user_ids must have both users"
  }

  assert {
    condition     = output.permission_sets["read_only"].name == "ReadOnlyAccess" && output.permission_sets["read_only"].session_duration == "PT8H"
    error_message = "permission_sets must expose name and duration"
  }
}

run "removing_a_user_plans_its_destroy" {
  command = plan

  variables {
    users = {
      alice = {
        given_name  = "Alice"
        family_name = "Example"
        email       = "alice@example.com"
      }
    }
    assignments = [
      { user = "alice", permission_set = "administrator", account_id = "111111111111" },
    ]
  }

  assert {
    condition     = keys(aws_identitystore_user.this) == ["alice"]
    error_message = "bob must be gone from the plan"
  }
}

run "rejects_bad_user_name" {
  command = plan
  variables {
    users       = { "bad name" = { given_name = "A", family_name = "B", email = "a@example.com" } }
    assignments = []
  }
  expect_failures = [var.users]
}

run "rejects_empty_names" {
  command = plan
  variables {
    users       = { alice = { given_name = " ", family_name = "B", email = "a@example.com" } }
    assignments = []
  }
  expect_failures = [var.users]
}

run "rejects_bad_email" {
  command = plan
  variables {
    users       = { alice = { given_name = "A", family_name = "B", email = "not-an-email" } }
    assignments = []
  }
  expect_failures = [var.users]
}

run "rejects_bad_set_name" {
  command = plan
  variables {
    permission_sets = {
      administrator = { name = "Admin.Access", managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"] }
    }
    assignments = []
  }
  expect_failures = [var.permission_sets]
}

run "rejects_too_long_set_name" {
  command = plan
  variables {
    permission_sets = {
      administrator = { name = "AdministratorAccessAdministratorAccess", managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"] }
    }
    assignments = []
  }
  expect_failures = [var.permission_sets]
}

run "rejects_duplicate_set_names" {
  command = plan
  variables {
    permission_sets = {
      administrator = { name = "Same", managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"] }
      read_only     = { name = "Same", managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] }
    }
    assignments = []
  }
  expect_failures = [var.permission_sets]
}

run "rejects_bad_session_duration_over" {
  command = plan
  variables {
    permission_sets = {
      administrator = { name = "A", session_duration = "PT13H", managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"] }
    }
    assignments = []
  }
  expect_failures = [var.permission_sets]
}

run "rejects_bad_session_duration_zero" {
  command = plan
  variables {
    permission_sets = {
      administrator = { name = "A", session_duration = "PT0H", managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"] }
    }
    assignments = []
  }
  expect_failures = [var.permission_sets]
}

run "rejects_bad_session_duration_fractional" {
  command = plan
  variables {
    permission_sets = {
      administrator = { name = "A", session_duration = "PT1H30M", managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"] }
    }
    assignments = []
  }
  expect_failures = [var.permission_sets]
}

run "rejects_wildcard_policy_arn" {
  command = plan
  variables {
    permission_sets = {
      administrator = { name = "A", managed_policy_arns = ["arn:aws:iam::aws:policy/*"] }
    }
    assignments = []
  }
  expect_failures = [var.permission_sets]
}

run "rejects_assignment_to_unknown_user" {
  command = plan
  variables {
    assignments = [{ user = "carol", permission_set = "administrator", account_id = "111111111111" }]
  }
  expect_failures = [var.assignments]
}

run "rejects_assignment_to_unknown_set" {
  command = plan
  variables {
    assignments = [{ user = "alice", permission_set = "owner", account_id = "111111111111" }]
  }
  expect_failures = [var.assignments]
}

run "rejects_bad_account_id" {
  command = plan
  variables {
    assignments = [{ user = "alice", permission_set = "administrator", account_id = "1234" }]
  }
  expect_failures = [var.assignments]
}

run "rejects_duplicate_assignment" {
  command = plan
  variables {
    assignments = [
      { user = "alice", permission_set = "administrator", account_id = "111111111111" },
      { user = "alice", permission_set = "administrator", account_id = "111111111111" },
    ]
  }
  expect_failures = [var.assignments]
}

run "rejects_a_malformed_instance_arn" {
  command = plan
  variables {
    instance_arn = "arn:aws:sso:::instance/ins-0123"
  }
  expect_failures = [var.instance_arn]
}

run "rejects_a_malformed_identity_store_id" {
  command = plan
  variables {
    identity_store_id = "0123456789"
  }
  expect_failures = [var.identity_store_id]
}
