# alternate-contacts

Part of [`Jaws-Platform/jaws-foundation/aws`](https://registry.terraform.io/modules/Jaws-Platform/jaws-foundation/aws/latest) · [Registry](https://registry.terraform.io/modules/Jaws-Platform/jaws-foundation/aws/latest/submodules/alternate-contacts) · [Source](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/tree/main/modules/alternate-contacts)

AWS account alternate contacts: the billing, security and operations contacts
AWS writes to about an account, besides its root user. It creates one
`aws_account_alternate_contact` per entry of `contacts`, and manages those
contacts only: an account's other types are left as they are.

- **One entry per account and type**, keyed by a stable key you choose (for
  example `production/security`). Entries are created with `for_each`, so
  adding or removing one never moves another.
- **Run it with the management account's credentials.** An entry with a
  12-digit `account_id` writes that member account's contact; an entry with
  `account_id = null` writes the contact of the account whose credentials run
  it, the management account itself. AWS does not let the management account
  name itself by ID.
- **Contacts are personal data.** The `contacts` input is `sensitive`, and the
  `contacts` output holds only each entry's `account_id` and `type`, never a
  name, title, email or phone number.
- **No tags.** The resource takes none, so unlike the other modules here this
  one sets no `Component` tag.

## Before you use it

Writing a member account's contacts needs trusted access for AWS Account
Management in the organization. Enable it once, from the management account:

```sh
aws organizations enable-aws-service-access --service-principal account.amazonaws.com
```

The management account's own contacts (`account_id = null`) need no such
step.

## Removing an entry deletes the contact

Removing an entry from `contacts` deletes that contact in AWS, which is
Terraform's normal behavior. To stop managing a contact but leave it in AWS,
the calling stack removes it from state instead, with a `removed` block:

```hcl
removed {
  from = module.alternate_contacts.aws_account_alternate_contact.this["production/security"]

  lifecycle {
    destroy = false
  }
}
```

The module cannot decide this for you: which entries to pass, and which to
forget rather than delete, is the caller's choice.

## Usage

```hcl
module "alternate_contacts" {
  source  = "Jaws-Platform/jaws-foundation/aws//modules/alternate-contacts"
  version = "0.6.0" # x-release-please-version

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
```

The limits match AWS's: `name` is 1 to 64 characters, `title` 1 to 50,
`email` an email address of at most 254, and `phone` 1 to 25 characters from
digits, spaces and `+ - ( )`.

See the [AWS guide to alternate contacts](https://docs.aws.amazon.com/accounts/latest/reference/manage-acct-update-contact-alternate.html).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.11 |
| aws | ~> 6.0 |

## Providers

| Name | Version |
| ---- | ------- |
| aws | ~> 6.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_account_alternate_contact.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/account_alternate_contact) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| contacts | The alternate contacts to manage, keyed by a stable caller-chosen key (for example `production/security`), one per account and type. `account_id` is a member account's 12-digit ID, which needs trusted access for AWS Account Management in the organization, or `null` for the account whose credentials run the module. `type` is `BILLING`, `SECURITY` or `OPERATIONS`. Removing an entry deletes that contact in AWS. The whole input is sensitive, because contacts are personal data. | <pre>map(object({<br/>    account_id = optional(string)<br/>    type       = string<br/>    name       = string<br/>    title      = string<br/>    email      = string<br/>    phone      = string<br/>  }))</pre> | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| contacts | The managed contacts, keyed like `var.contacts`: each one's `account_id` (`null` for the account that runs the module) and `type`. Names, titles, emails and phone numbers are left out, because they are personal data. |
<!-- END_TF_DOCS -->
