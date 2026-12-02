output "contacts" {
  description = "The managed contacts, keyed like `var.contacts`: each one's `account_id` (`null` for the account that runs the module) and `type`. Names, titles, emails and phone numbers are left out, because they are personal data."
  value = {
    for k, c in aws_account_alternate_contact.this : k => {
      account_id = nonsensitive(c.account_id)
      type       = nonsensitive(c.alternate_contact_type)
    }
  }
}
