output "user_ids" {
  description = "Identity store ID of each user, keyed by user name."
  value       = { for k, u in aws_identitystore_user.this : k => u.user_id }
}

output "permission_sets" {
  description = "Each permission set's ARN, name (the `sso_role_name` of an AWS CLI profile) and session duration, keyed like `var.permission_sets`."
  value = {
    for k, s in aws_ssoadmin_permission_set.this : k => {
      arn              = s.arn
      name             = s.name
      session_duration = s.session_duration
    }
  }
}

output "role_arns" {
  description = "Full ARN, path included, of the IAM role Identity Center provisioned for each permission set in the provider's account (`arn:aws:iam::<account>:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_<name>_<suffix>`): the value `aws:PrincipalArn` takes in bucket policies. Null until IAM lists the role (or if the set is not assigned in that account); run `terraform apply -refresh-only` if it is null after the first apply."
  value       = { for k, r in data.aws_iam_roles.provisioned : k => try(one(r.arns), null) }
}

output "role_path_prefix" {
  description = "IAM path of every role Identity Center provisions."
  value       = local.role_path_prefix
}

output "role_name_patterns" {
  description = "Regular expression matching each permission set's provisioned role name, keyed like `var.permission_sets`."
  value       = local.role_name_patterns
}
