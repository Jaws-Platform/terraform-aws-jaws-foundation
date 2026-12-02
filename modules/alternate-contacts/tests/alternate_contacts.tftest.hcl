mock_provider "aws" {}

variables {
  contacts = {
    "production/security" = {
      account_id = "222222222222"
      type       = "SECURITY"
      name       = "Security Team"
      title      = "Security"
      email      = "security@example.com"
      phone      = "+1-555-0101"
    }
    "management/billing" = {
      account_id = null
      type       = "BILLING"
      name       = "Finance Team"
      title      = "Billing"
      email      = "billing@example.com"
      phone      = "+1 (555) 0100"
    }
  }
}

run "one_contact_per_entry" {
  command = plan

  assert {
    condition     = length(aws_account_alternate_contact.this) == 2
    error_message = "every entry of var.contacts must become one contact"
  }
}

run "member_account_contact" {
  command = plan

  assert {
    condition     = aws_account_alternate_contact.this["production/security"].account_id == "222222222222"
    error_message = "a member account's contact must be written with its account_id"
  }

  assert {
    condition     = aws_account_alternate_contact.this["production/security"].alternate_contact_type == "SECURITY"
    error_message = "type must become alternate_contact_type"
  }

  assert {
    condition     = aws_account_alternate_contact.this["production/security"].name == "Security Team"
    error_message = "name must pass through"
  }

  assert {
    condition     = aws_account_alternate_contact.this["production/security"].title == "Security"
    error_message = "title must pass through"
  }

  assert {
    condition     = aws_account_alternate_contact.this["production/security"].email_address == "security@example.com"
    error_message = "email must become email_address"
  }

  assert {
    condition     = aws_account_alternate_contact.this["production/security"].phone_number == "+1-555-0101"
    error_message = "phone must become phone_number"
  }
}

run "management_account_contact_has_no_account_id" {
  command = plan

  assert {
    condition     = aws_account_alternate_contact.this["management/billing"].account_id == null
    error_message = "the running account's contact must be written without account_id"
  }

  assert {
    condition     = aws_account_alternate_contact.this["management/billing"].alternate_contact_type == "BILLING"
    error_message = "type must become alternate_contact_type"
  }
}

run "output_leaves_out_personal_data" {
  command = plan

  assert {
    condition     = toset(keys(output.contacts)) == toset(["production/security", "management/billing"])
    error_message = "contacts must be keyed like var.contacts"
  }

  assert {
    condition     = alltrue([for k, c in output.contacts : toset(keys(c)) == toset(["account_id", "type"])])
    error_message = "each contact must hold only its account_id and type: no name, title, email or phone"
  }

  assert {
    condition     = output.contacts["production/security"].account_id == "222222222222" && output.contacts["production/security"].type == "SECURITY"
    error_message = "a member account's contact must report its account_id and type"
  }

  assert {
    condition     = output.contacts["management/billing"].account_id == null && output.contacts["management/billing"].type == "BILLING"
    error_message = "the running account's contact must report a null account_id and its type"
  }
}

run "account_id_omitted_means_the_running_account" {
  command = plan

  variables {
    contacts = {
      "management/operations" = {
        type  = "OPERATIONS"
        name  = "Operations Team"
        title = "Operations"
        email = "ops@example.com"
        phone = "5550102"
      }
    }
  }

  assert {
    condition     = aws_account_alternate_contact.this["management/operations"].account_id == null
    error_message = "an omitted account_id must mean the running account"
  }
}

run "accepts_the_limits" {
  command = plan

  variables {
    contacts = {
      "longest" = {
        account_id = "333333333333"
        type       = "OPERATIONS"
        name       = "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn"
        title      = "tttttttttttttttttttttttttttttttttttttttttttttttttt"
        email      = "a@eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee.com"
        phone      = "+1 (555) 010-0100 000 000"
      }
    }
  }

  assert {
    condition     = length(aws_account_alternate_contact.this) == 1
    error_message = "values at the limits must be accepted"
  }
}

run "accepts_no_contacts" {
  command = plan

  variables {
    contacts = {}
  }

  assert {
    condition     = length(aws_account_alternate_contact.this) == 0
    error_message = "an empty map must manage nothing"
  }
}

run "rejects_an_account_id_that_is_not_12_digits" {
  command = plan

  variables {
    contacts = {
      "bad" = { account_id = "12345", type = "SECURITY", name = "n", title = "t", email = "a@example.com", phone = "1" }
    }
  }

  expect_failures = [var.contacts]
}

run "rejects_an_unknown_type" {
  command = plan

  variables {
    contacts = {
      "bad" = { account_id = null, type = "security", name = "n", title = "t", email = "a@example.com", phone = "1" }
    }
  }

  expect_failures = [var.contacts]
}

run "rejects_an_empty_name" {
  command = plan

  variables {
    contacts = {
      "bad" = { account_id = null, type = "SECURITY", name = "", title = "t", email = "a@example.com", phone = "1" }
    }
  }

  expect_failures = [var.contacts]
}

run "rejects_a_name_over_64_characters" {
  command = plan

  variables {
    contacts = {
      "bad" = { account_id = null, type = "SECURITY", name = "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn", title = "t", email = "a@example.com", phone = "1" }
    }
  }

  expect_failures = [var.contacts]
}

run "rejects_an_empty_title" {
  command = plan

  variables {
    contacts = {
      "bad" = { account_id = null, type = "SECURITY", name = "n", title = "", email = "a@example.com", phone = "1" }
    }
  }

  expect_failures = [var.contacts]
}

run "rejects_a_title_over_50_characters" {
  command = plan

  variables {
    contacts = {
      "bad" = { account_id = null, type = "SECURITY", name = "n", title = "ttttttttttttttttttttttttttttttttttttttttttttttttttt", email = "a@example.com", phone = "1" }
    }
  }

  expect_failures = [var.contacts]
}

run "rejects_an_email_that_is_not_an_address" {
  command = plan

  variables {
    contacts = {
      "bad" = { account_id = null, type = "SECURITY", name = "n", title = "t", email = "security", phone = "1" }
    }
  }

  expect_failures = [var.contacts]
}

run "rejects_an_email_over_254_characters" {
  command = plan

  variables {
    contacts = {
      "bad" = { account_id = null, type = "SECURITY", name = "n", title = "t", email = "a@eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee.com", phone = "1" }
    }
  }

  expect_failures = [var.contacts]
}

run "rejects_an_empty_phone" {
  command = plan

  variables {
    contacts = {
      "bad" = { account_id = null, type = "SECURITY", name = "n", title = "t", email = "a@example.com", phone = "" }
    }
  }

  expect_failures = [var.contacts]
}

run "rejects_a_phone_over_25_characters" {
  command = plan

  variables {
    contacts = {
      "bad" = { account_id = null, type = "SECURITY", name = "n", title = "t", email = "a@example.com", phone = "+1 (555) 010-0100 000 0000" }
    }
  }

  expect_failures = [var.contacts]
}

run "rejects_a_phone_with_letters" {
  command = plan

  variables {
    contacts = {
      "bad" = { account_id = null, type = "SECURITY", name = "n", title = "t", email = "a@example.com", phone = "555-CALL" }
    }
  }

  expect_failures = [var.contacts]
}

run "rejects_two_entries_for_one_account_and_type" {
  command = plan

  variables {
    contacts = {
      "first"  = { account_id = "222222222222", type = "SECURITY", name = "n", title = "t", email = "a@example.com", phone = "1" }
      "second" = { account_id = "222222222222", type = "SECURITY", name = "m", title = "u", email = "b@example.com", phone = "2" }
    }
  }

  expect_failures = [var.contacts]
}

run "rejects_two_entries_for_the_running_account_and_one_type" {
  command = plan

  variables {
    contacts = {
      "first"  = { account_id = null, type = "BILLING", name = "n", title = "t", email = "a@example.com", phone = "1" }
      "second" = { account_id = null, type = "BILLING", name = "m", title = "u", email = "b@example.com", phone = "2" }
    }
  }

  expect_failures = [var.contacts]
}
