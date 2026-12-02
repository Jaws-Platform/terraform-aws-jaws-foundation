variable "contacts" {
  description = "The alternate contacts to manage, keyed by a stable caller-chosen key (for example `production/security`), one per account and type. `account_id` is a member account's 12-digit ID, which needs trusted access for AWS Account Management in the organization, or `null` for the account whose credentials run the module. `type` is `BILLING`, `SECURITY` or `OPERATIONS`. Removing an entry deletes that contact in AWS. The whole input is sensitive, because contacts are personal data."
  type = map(object({
    account_id = optional(string)
    type       = string
    name       = string
    title      = string
    email      = string
    phone      = string
  }))
  sensitive = true
  nullable  = false

  validation {
    condition     = alltrue([for k, c in var.contacts : c.account_id == null || can(regex("^[0-9]{12}$", c.account_id))])
    error_message = "every account_id must be a 12-digit account ID, or null for the account that runs the module."
  }

  validation {
    condition     = alltrue([for k, c in var.contacts : contains(["BILLING", "SECURITY", "OPERATIONS"], c.type)])
    error_message = "every type must be one of `BILLING`, `SECURITY` or `OPERATIONS`."
  }

  validation {
    condition     = alltrue([for k, c in var.contacts : length(c.name) >= 1 && length(c.name) <= 64])
    error_message = "every name must be 1 to 64 characters."
  }

  validation {
    condition     = alltrue([for k, c in var.contacts : length(c.title) >= 1 && length(c.title) <= 50])
    error_message = "every title must be 1 to 50 characters."
  }

  validation {
    condition     = alltrue([for k, c in var.contacts : length(c.email) <= 254 && can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", c.email))])
    error_message = "every email must be an email address of at most 254 characters."
  }

  validation {
    condition     = alltrue([for k, c in var.contacts : can(regex("^[0-9 +()-]{1,25}$", c.phone))])
    error_message = "every phone must be 1 to 25 characters from digits, spaces and `+ - ( )`."
  }

  validation {
    condition     = length(distinct([for k, c in var.contacts : "${coalesce(c.account_id, "self")}/${c.type}"])) == length(var.contacts)
    error_message = "each account and type may appear in only one entry: remove the duplicate."
  }
}
