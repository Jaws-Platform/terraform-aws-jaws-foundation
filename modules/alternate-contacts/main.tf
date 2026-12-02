# One alternate contact per entry. The keys are caller-chosen and carry no
# personal data, so they are declassified for `for_each` (which refuses
# sensitive values); the contact details stay sensitive.
#
# The resource takes no tags, so unlike the other modules here this one sets
# no `Component` tag.
resource "aws_account_alternate_contact" "this" {
  for_each = toset(nonsensitive(keys(var.contacts)))

  account_id             = var.contacts[each.key].account_id
  alternate_contact_type = var.contacts[each.key].type
  name                   = var.contacts[each.key].name
  title                  = var.contacts[each.key].title
  email_address          = var.contacts[each.key].email
  phone_number           = var.contacts[each.key].phone
}
