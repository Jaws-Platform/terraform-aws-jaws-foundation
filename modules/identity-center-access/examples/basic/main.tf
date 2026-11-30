module "context" {
  source = "../../../context"

  name_root    = "acme"
  managed_by   = "acme-infra"
  owner        = "acme"
  organization = "acme"
  project      = "infra"
  environment  = "prod"
  repository   = "acme/acme-infra"
}

provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = module.context.tags
  }
}

data "aws_caller_identity" "current" {}

# The organization instance, enabled once in the console.
data "aws_ssoadmin_instances" "this" {}

module "access" {
  source = "../../"

  instance_arn      = one(data.aws_ssoadmin_instances.this.arns)
  identity_store_id = one(data.aws_ssoadmin_instances.this.identity_store_ids)

  users = {
    jane = {
      given_name  = "Jane"
      family_name = "Doe"
      email       = "jane@example.com"
    }
    sam = {
      given_name  = "Sam"
      family_name = "Roe"
      email       = "sam@example.com"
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
    }
  }

  assignments = [
    { user = "jane", permission_set = "administrator", account_id = data.aws_caller_identity.current.account_id },
    { user = "jane", permission_set = "read_only", account_id = "222222222222" },
    { user = "sam", permission_set = "read_only", account_id = "222222222222" },
  ]
}

output "role_arns" {
  value = module.access.role_arns
}
