# identity-center-access

Part of [`Jaws-Platform/jaws-foundation/aws`](https://registry.terraform.io/modules/Jaws-Platform/jaws-foundation/aws/latest) · [Registry](https://registry.terraform.io/modules/Jaws-Platform/jaws-foundation/aws/latest/submodules/identity-center-access) · [Source](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/tree/main/modules/identity-center-access)

Several IAM Identity Center users, permission sets and assignments: people's
short-lived console and CLI access, with no IAM user and no access key. It
creates:

- each user in the instance's identity store (no groups);
- each permission set, with its managed policies and optional inline policy;
- each assignment of a permission set to a user in an account (`assignments`);
- a lookup of the IAM role Identity Center provisions for each permission set
  in the provider's account, exported as `role_arns`.

The person signs in at the instance's AWS access portal and, from the CLI,
with `aws sso login`. The CLI and SDKs renew the permission set's credentials
(`session_duration`, one hour by default) until the Identity Center sign-in
itself expires.

## Before you use it

The module needs an **organization instance** of IAM Identity Center, which
can only be enabled in the console, from an organization's management account
(a standalone account's console offers to create the organization). Do not
run `aws sso-admin create-instance`: it creates an *account* instance, which
cannot grant access to AWS accounts and cannot be converted later. Pass the
instance from `data.aws_ssoadmin_instances`.

A few instance settings have no API and stay in the console: the MFA rules,
the sign-in session length, and **Send email OTP** for users created from the
API. The user this module creates has no password; with that setting on, the
first sign-in emails a one-time password, and otherwise you generate one in
the console.

## The provisioned role

Identity Center provisions the permission set as an IAM role named
`AWSReservedSSO_<permission set>_<suffix>` under the path
`/aws-reserved/sso.amazonaws.com/`. AWS generates the suffix, and IAM refuses
edits to the role, so nothing outside Identity Center can change it.

`role_arns` holds, per permission set, that role's full ARN, path included, which is what
`aws:PrincipalArn` holds in a bucket policy. IAM can take a moment to list a
new role, so it may be null right after the first apply: run
`terraform apply -refresh-only` to fill it in.
The lookup covers the provider's account only.

## Lifecycle

The permission sets have `prevent_destroy`. Recreating one (for example by
renaming its `name`) provisions a new role with a new suffix, which breaks
every policy that names the old ARN; to remove one on purpose,
`terraform state rm` it first. Users have no such guard: removing a key from
`users` deletes the user and their registered MFA devices.

Each permission set `name` is limited to `A-Z a-z 0-9 _ -` so it can be
matched in the role lookup without escaping.

## Usage

```hcl
data "aws_ssoadmin_instances" "this" {}

module "access" {
  source  = "Jaws-Platform/jaws-foundation/aws//modules/identity-center-access"
  version = "0.6.0" # x-release-please-version

  instance_arn      = one(data.aws_ssoadmin_instances.this.arns)
  identity_store_id = one(data.aws_ssoadmin_instances.this.identity_store_ids)

  users = {
    jane = { given_name = "Jane", family_name = "Doe", email = "jane@example.com" }
  }

  permission_sets = {
    administrator = {
      name                = "AdministratorAccess"
      managed_policy_arns = ["arn:aws:iam::aws:policy/AdministratorAccess"]
    }
  }

  assignments = [
    { user = "jane", permission_set = "administrator", account_id = "111111111111" },
  ]
}
```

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
| [aws_identitystore_user.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/identitystore_user) | resource |
| [aws_ssoadmin_account_assignment.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_account_assignment) | resource |
| [aws_ssoadmin_managed_policy_attachment.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_managed_policy_attachment) | resource |
| [aws_ssoadmin_permission_set.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_permission_set) | resource |
| [aws_ssoadmin_permission_set_inline_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssoadmin_permission_set_inline_policy) | resource |
| [aws_iam_roles.provisioned](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_roles) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| assignments | Which user gets which permission set in which account: `user` is a key of `users`, `permission_set` a key of `permission_sets`, `account_id` a 12-digit string. Identity Center provisions the set's role in each account; `role_arns` is the role in the account the provider runs in only. | <pre>list(object({<br/>    user           = string<br/>    permission_set = string<br/>    account_id     = string<br/>  }))</pre> | n/a | yes |
| identity\_store\_id | ID of the instance's identity store, from `data.aws_ssoadmin_instances` (for example `d-0123456789`). | `string` | n/a | yes |
| instance\_arn | ARN of the IAM Identity Center organization instance, from `data.aws_ssoadmin_instances` (for example `arn:aws:sso:::instance/ssoins-0123456789abcdef`). The instance must already be enabled in the console; this module cannot create one. | `string` | n/a | yes |
| permission\_sets | The permission sets, keyed by a caller-chosen key (the key is part of resource addresses, so renaming it recreates nothing in AWS but moves state). `name` is the permission set's name: Identity Center provisions its IAM role as `AWSReservedSSO_<name>_<suffix>`, and a CLI profile's `sso_role_name` is this name. `session_duration` is whole hours from `PT1H` to `PT12H`. | <pre>map(object({<br/>    name                = string<br/>    description         = optional(string, "")<br/>    session_duration    = optional(string, "PT1H")<br/>    managed_policy_arns = list(string)<br/>    inline_policy       = optional(string)<br/>  }))</pre> | n/a | yes |
| users | The Identity Center users, keyed by user name (1-128 characters from `A-Z a-z 0-9 + = , . @ _ -`, which is what the person signs in to the access portal with). `display_name` defaults to `<given_name> <family_name>`. Users are created without a password: the person sets one at first sign-in through Identity Center's email one-time password. Removing a key deletes the user, and with it their registered MFA devices. | <pre>map(object({<br/>    given_name   = string<br/>    family_name  = string<br/>    email        = string<br/>    display_name = optional(string)<br/>  }))</pre> | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| permission\_sets | Each permission set's ARN, name (the `sso_role_name` of an AWS CLI profile) and session duration, keyed like `var.permission_sets`. |
| role\_arns | Full ARN, path included, of the IAM role Identity Center provisioned for each permission set in the provider's account (`arn:aws:iam::<account>:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_<name>_<suffix>`): the value `aws:PrincipalArn` takes in bucket policies. Null until IAM lists the role (or if the set is not assigned in that account); run `terraform apply -refresh-only` if it is null after the first apply. |
| role\_name\_patterns | Regular expression matching each permission set's provisioned role name, keyed like `var.permission_sets`. |
| role\_path\_prefix | IAM path of every role Identity Center provisions. |
| user\_ids | Identity store ID of each user, keyed by user name. |
<!-- END_TF_DOCS -->
