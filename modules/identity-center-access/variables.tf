variable "instance_arn" {
  description = "ARN of the IAM Identity Center organization instance, from `data.aws_ssoadmin_instances` (for example `arn:aws:sso:::instance/ssoins-0123456789abcdef`). The instance must already be enabled in the console; this module cannot create one."
  type        = string

  validation {
    condition     = can(regex("^arn:aws:sso:::instance/ssoins-[0-9a-f]{16}$", var.instance_arn))
    error_message = "instance_arn must look like `arn:aws:sso:::instance/ssoins-0123456789abcdef`."
  }
}

variable "identity_store_id" {
  description = "ID of the instance's identity store, from `data.aws_ssoadmin_instances` (for example `d-0123456789`)."
  type        = string

  validation {
    condition     = can(regex("^d-[0-9a-f]{10}$", var.identity_store_id))
    error_message = "identity_store_id must look like `d-0123456789`."
  }
}

variable "users" {
  description = "The Identity Center users, keyed by user name (1-128 characters from `A-Z a-z 0-9 + = , . @ _ -`, which is what the person signs in to the access portal with). `display_name` defaults to `<given_name> <family_name>`. Users are created without a password: the person sets one at first sign-in through Identity Center's email one-time password. Removing a key deletes the user, and with it their registered MFA devices."
  type = map(object({
    given_name   = string
    family_name  = string
    email        = string
    display_name = optional(string)
  }))

  validation {
    condition     = alltrue([for k, u in var.users : can(regex("^[A-Za-z0-9+=,.@_-]{1,128}$", k))])
    error_message = "every user name (map key) must be 1-128 characters from `A-Z a-z 0-9 + = , . @ _ -`."
  }

  validation {
    condition     = alltrue([for k, u in var.users : trimspace(u.given_name) != "" && trimspace(u.family_name) != ""])
    error_message = "every user's given_name and family_name must not be empty."
  }

  validation {
    condition     = alltrue([for k, u in var.users : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", u.email))])
    error_message = "every user's email must be an email address."
  }
}

variable "permission_sets" {
  description = "The permission sets, keyed by a caller-chosen key (the key is part of resource addresses, so renaming it recreates nothing in AWS but moves state). `name` is the permission set's name: Identity Center provisions its IAM role as `AWSReservedSSO_<name>_<suffix>`, and a CLI profile's `sso_role_name` is this name. `session_duration` is whole hours from `PT1H` to `PT12H`."
  type = map(object({
    name                = string
    description         = optional(string, "")
    session_duration    = optional(string, "PT1H")
    managed_policy_arns = list(string)
    inline_policy       = optional(string)
  }))

  validation {
    condition     = alltrue([for k, s in var.permission_sets : can(regex("^[A-Za-z0-9_-]{1,32}$", s.name))])
    error_message = "every permission set name must be 1-32 characters from `A-Z a-z 0-9 _ -`."
  }

  validation {
    condition     = length(distinct([for k, s in var.permission_sets : s.name])) == length(var.permission_sets)
    error_message = "permission set names must be unique."
  }

  validation {
    condition     = alltrue([for k, s in var.permission_sets : can(regex("^PT([1-9]|1[0-2])H$", s.session_duration))])
    error_message = "every session_duration must be whole hours from PT1H to PT12H, for example `PT1H`."
  }

  validation {
    condition     = alltrue([for k, s in var.permission_sets : alltrue([for a in s.managed_policy_arns : can(regex("^arn:aws:iam::(aws|[0-9]{12}):policy/[^*?]+$", a))])])
    error_message = "every managed policy must be an IAM policy ARN without wildcards, for example `arn:aws:iam::aws:policy/AdministratorAccess`."
  }
}

variable "assignments" {
  description = "Which user gets which permission set in which account: `user` is a key of `users`, `permission_set` a key of `permission_sets`, `account_id` a 12-digit string. Identity Center provisions the set's role in each account; `role_arns` is the role in the account the provider runs in only."
  type = list(object({
    user           = string
    permission_set = string
    account_id     = string
  }))

  validation {
    condition     = alltrue([for a in var.assignments : can(regex("^[0-9]{12}$", a.account_id))])
    error_message = "every assignment's account_id must be a 12-digit AWS account ID."
  }

  validation {
    condition     = alltrue([for a in var.assignments : contains(keys(var.users), a.user)])
    error_message = "every assignment's user must be a key of var.users."
  }

  validation {
    condition     = alltrue([for a in var.assignments : contains(keys(var.permission_sets), a.permission_set)])
    error_message = "every assignment's permission_set must be a key of var.permission_sets."
  }

  validation {
    condition     = length(distinct([for a in var.assignments : "${a.user}|${a.permission_set}|${a.account_id}"])) == length(var.assignments)
    error_message = "assignments must not repeat the same user, permission set and account."
  }
}
