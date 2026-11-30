# Several Identity Center users, permission sets and assignments: people's
# short-lived console and CLI access, with no IAM user and no access key.
#
# Everything is a map keyed by a name the caller chooses, so adding or removing
# one entry touches only that entry.
#
# The permission sets refuse to be destroyed. Recreating one makes Identity
# Center provision a new role with a new generated suffix, which breaks every
# policy that names the old role's ARN; remove the lifecycle block in a fork,
# or `terraform state rm` first. Users do NOT refuse: deleting a user (and the
# MFA devices they registered) is deliberate, so removing a key from `users`
# plans its destruction.

locals {
  # The role Identity Center provisions in an account for a permission set.
  # Set names are limited to [A-Za-z0-9_-], so they need no escaping.
  role_path_prefix = "/aws-reserved/sso.amazonaws.com/"
  role_name_patterns = {
    for k, s in var.permission_sets : k => "^AWSReservedSSO_${s.name}_[0-9a-f]+$"
  }

  policy_attachments = merge([
    for k, s in var.permission_sets : {
      for arn in s.managed_policy_arns : "${k}|${arn}" => { permission_set = k, arn = arn }
    }
  ]...)

  inline_policies = { for k, s in var.permission_sets : k => s.inline_policy if s.inline_policy != null }

  assignments = {
    for a in var.assignments : "${a.user}|${a.permission_set}|${a.account_id}" => a
  }
}

resource "aws_identitystore_user" "this" {
  for_each = var.users

  identity_store_id = var.identity_store_id

  user_name    = each.key
  display_name = coalesce(each.value.display_name, "${each.value.given_name} ${each.value.family_name}")

  name {
    given_name  = each.value.given_name
    family_name = each.value.family_name
  }

  emails {
    value   = each.value.email
    primary = true
  }
}

resource "aws_ssoadmin_permission_set" "this" {
  for_each = var.permission_sets

  instance_arn     = var.instance_arn
  name             = each.value.name
  description      = each.value.description == "" ? null : each.value.description
  session_duration = each.value.session_duration

  tags = {
    Component = "identity-center-access"
  }

  # Renaming a set recreates it, and its role with a new suffix.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_ssoadmin_managed_policy_attachment" "this" {
  for_each = local.policy_attachments

  instance_arn       = var.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this[each.value.permission_set].arn
  managed_policy_arn = each.value.arn
}

resource "aws_ssoadmin_permission_set_inline_policy" "this" {
  for_each = local.inline_policies

  instance_arn       = var.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this[each.key].arn
  inline_policy      = each.value
}

resource "aws_ssoadmin_account_assignment" "this" {
  for_each = local.assignments

  instance_arn       = var.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this[each.value.permission_set].arn

  principal_type = "USER"
  principal_id   = aws_identitystore_user.this[each.value.user].user_id

  target_type = "AWS_ACCOUNT"
  target_id   = each.value.account_id

  # Provision the role with its policies already attached.
  depends_on = [
    aws_ssoadmin_managed_policy_attachment.this,
    aws_ssoadmin_permission_set_inline_policy.this,
  ]
}

# The IAM role each assignment provisioned, in the provider's account. IAM can
# take a moment to list a new role, so this may come back empty right after
# the first apply; a `terraform apply -refresh-only` then fills in role_arns.
data "aws_iam_roles" "provisioned" {
  for_each = var.permission_sets

  path_prefix = local.role_path_prefix
  name_regex  = local.role_name_patterns[each.key]

  depends_on = [aws_ssoadmin_account_assignment.this]
}
