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

# The organization's management account's credentials: they can write their
# own account's contacts and, once trusted access for AWS Account Management
# is enabled, every member account's.
provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = module.context.tags
  }
}

module "alternate_contacts" {
  source = "../../"

  contacts = {
    "production/security" = {
      account_id = "222222222222" # a member account
      type       = "SECURITY"
      name       = "Security Team"
      title      = "Security"
      email      = "security@example.com"
      phone      = "+1-555-0101"
    }
    "management/billing" = {
      account_id = null # the management account itself
      type       = "BILLING"
      name       = "Finance Team"
      title      = "Billing"
      email      = "billing@example.com"
      phone      = "+1-555-0100"
    }
  }
}

output "contacts" {
  value = module.alternate_contacts.contacts
}
