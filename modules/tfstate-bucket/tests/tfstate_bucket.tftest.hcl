mock_provider "aws" {
  override_during = plan

  mock_resource "aws_s3_bucket" {
    defaults = {
      arn = "arn:aws:s3:::acme-technologies-tfstate"
      id  = "acme-technologies-tfstate"
    }
  }
}

variables {
  name = "acme-technologies-tfstate"
}

run "bucket_and_tags" {
  command = plan

  assert {
    condition     = aws_s3_bucket.this.bucket == "acme-technologies-tfstate"
    error_message = "bucket name must be var.name"
  }

  assert {
    condition     = aws_s3_bucket.this.tags["Name"] == "acme-technologies-tfstate"
    error_message = "Name tag must equal the bucket name"
  }

  assert {
    condition     = aws_s3_bucket.this.tags == tomap({ Name = "acme-technologies-tfstate", Component = "terraform-state" })
    error_message = "tags must be exactly Name and Component = terraform-state"
  }
}

run "versioning_enabled" {
  command = plan

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "versioning must be Enabled"
  }
}

run "sse_s3_with_bucket_key" {
  command = plan

  assert {
    condition = (
      one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256" &&
      one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled == true
    )
    error_message = "encryption must be SSE-S3 (AES256) with bucket_key_enabled"
  }
}

run "public_access_fully_blocked" {
  command = plan

  assert {
    condition = (
      aws_s3_bucket_public_access_block.this.block_public_acls &&
      aws_s3_bucket_public_access_block.this.block_public_policy &&
      aws_s3_bucket_public_access_block.this.ignore_public_acls &&
      aws_s3_bucket_public_access_block.this.restrict_public_buckets
    )
    error_message = "all four Block Public Access flags must be true"
  }
}

run "bucket_owner_enforced" {
  command = plan

  assert {
    condition     = aws_s3_bucket_ownership_controls.this.rule[0].object_ownership == "BucketOwnerEnforced"
    error_message = "object ownership must be BucketOwnerEnforced"
  }
}

run "policy_denies_insecure_transport" {
  command = plan

  assert {
    condition     = length(jsondecode(aws_s3_bucket_policy.this.policy).Statement) == 1
    error_message = "bucket policy must have exactly one statement"
  }

  assert {
    condition = (
      jsondecode(aws_s3_bucket_policy.this.policy).Statement[0].Sid == "DenyInsecureTransport" &&
      jsondecode(aws_s3_bucket_policy.this.policy).Statement[0].Effect == "Deny" &&
      jsondecode(aws_s3_bucket_policy.this.policy).Statement[0].Principal == "*" &&
      jsondecode(aws_s3_bucket_policy.this.policy).Statement[0].Action == "s3:*" &&
      jsondecode(aws_s3_bucket_policy.this.policy).Statement[0].Resource == [
        "arn:aws:s3:::acme-technologies-tfstate",
        "arn:aws:s3:::acme-technologies-tfstate/*",
      ] &&
      jsondecode(aws_s3_bucket_policy.this.policy).Statement[0].Condition.Bool["aws:SecureTransport"] == "false"
    )
    error_message = "bucket policy must deny s3:* on the bucket and its objects when aws:SecureTransport is false"
  }
}

run "outputs" {
  command = plan

  assert {
    condition     = output.name == "acme-technologies-tfstate" && output.arn == "arn:aws:s3:::acme-technologies-tfstate"
    error_message = "outputs name and arn must describe the bucket"
  }
}

run "rejects_invalid_bucket_name" {
  command = plan

  variables {
    name = "Not_A_Bucket"
  }

  expect_failures = [var.name]
}

# --- Hardened policy ----------------------------------------------------------

run "hardened_policy" {
  command = plan

  variables {
    admin_principal_arns = [
      "arn:aws:iam::123456789012:user/admin",
      "arn:aws:iam::123456789012:role/acme-technologies-infra-ci-apply",
    ]
    prefix_access = {
      "project=infra/env=prod/infra-prod.tfstate" = {
        read  = ["arn:aws:iam::123456789012:role/acme-technologies-infra-ci-plan"]
        write = ["arn:aws:iam::123456789012:role/acme-technologies-infra-ci-apply"]
      }
      "project=guitar/" = {
        read  = ["arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-plan"]
        write = ["arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-apply"]
      }
    }
  }

  assert {
    condition = [for s in jsondecode(output.policy).Statement : s.Sid] == [
      "DenyInsecureTransport",
      "DenyUnlistedListing",
      "DenyObjectsOutsidePrefixes",
      "DenyOutsidePrefix0",
      "DenyOutsidePrefix1",
      "DenyStateWritesByReaders",
      "DenyReplicationWrites",
      "DenyUnmanagedConfiguration",
    ]
    error_message = "the hardened policy must contain exactly the documented statements, in order"
  }

  # Replication writes objects with their own actions, which the object
  # statements above do not name: without this, anyone able to replicate a
  # bucket into this one could overwrite any prefix's state.
  assert {
    condition = (
      [for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyReplicationWrites"][0].Action == [
        "s3:ReplicateObject",
        "s3:ReplicateDelete",
        "s3:ReplicateTags",
        "s3:ObjectOwnerOverrideToBucketOwner",
      ] &&
      [for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyReplicationWrites"][0].Resource == "arn:aws:s3:::acme-technologies-tfstate/*" &&
      jsonencode([for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyReplicationWrites"][0].Condition.ArnNotEquals["aws:PrincipalArn"]) == jsonencode(var.admin_principal_arns)
    )
    error_message = "replication writes into any object must be denied to everyone but the admins"
  }

  assert {
    condition = alltrue([
      for s in jsondecode(output.policy).Statement : s.Effect == "Deny" && s.Principal == "*"
    ])
    error_message = "every statement must be a Deny for Principal = *; exemption must never grant access"
  }

  assert {
    condition = [for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyUnlistedListing"][0].Condition.ArnNotEquals["aws:PrincipalArn"] == [
      "arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-plan",
      "arn:aws:iam::123456789012:role/acme-technologies-infra-ci-plan",
      "arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-apply",
      "arn:aws:iam::123456789012:role/acme-technologies-infra-ci-apply",
      "arn:aws:iam::123456789012:user/admin",
    ]
    error_message = "only listed principals and admins may list the bucket"
  }

  assert {
    condition = (
      [for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyObjectsOutsidePrefixes"][0].NotResource == [
        "arn:aws:s3:::acme-technologies-tfstate/project=guitar/*",
        "arn:aws:s3:::acme-technologies-tfstate/project=infra/env=prod/infra-prod.tfstate*",
      ] &&
      jsonencode([for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyObjectsOutsidePrefixes"][0].Condition.ArnNotEquals["aws:PrincipalArn"]) == jsonencode(var.admin_principal_arns)
    )
    error_message = "objects outside every declared prefix must be reachable by admins only"
  }

  assert {
    condition = (
      [for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyOutsidePrefix0"][0].Resource == "arn:aws:s3:::acme-technologies-tfstate/project=guitar/*" &&
      [for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyOutsidePrefix0"][0].Condition.ArnNotEquals["aws:PrincipalArn"] == [
        "arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-plan",
        "arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-apply",
        "arn:aws:iam::123456789012:user/admin",
        "arn:aws:iam::123456789012:role/acme-technologies-infra-ci-apply",
      ]
    )
    error_message = "a prefix must be reachable only by its own readers, writers and the admins"
  }

  assert {
    condition = (
      [for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyStateWritesByReaders"][0].NotResource == [
        "arn:aws:s3:::acme-technologies-tfstate/project=guitar/*.tflock",
        "arn:aws:s3:::acme-technologies-tfstate/project=infra/env=prod/infra-prod.tfstate*.tflock",
      ] &&
      [for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyStateWritesByReaders"][0].Condition.ArnEquals["aws:PrincipalArn"] == [
        "arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-plan",
        "arn:aws:iam::123456789012:role/acme-technologies-infra-ci-plan",
      ]
    )
    error_message = "readers may write only .tflock objects"
  }

  assert {
    condition = (
      contains([for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyUnmanagedConfiguration"][0].Action, "s3:PutBucket*") &&
      [for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyUnmanagedConfiguration"][0].Resource == "arn:aws:s3:::acme-technologies-tfstate" &&
      jsonencode([for s in jsondecode(output.policy).Statement : s if s.Sid == "DenyUnmanagedConfiguration"][0].Condition.ArnNotEquals["aws:PrincipalArn"]) == jsonencode(var.admin_principal_arns)
    )
    error_message = "only admins may change bucket configuration, including the bucket policy"
  }

  assert {
    condition     = length(output.policy) <= 20480
    error_message = "the policy must fit S3's 20 KB bucket policy limit"
  }
}

run "no_reader_statement_without_readers" {
  command = plan

  variables {
    admin_principal_arns = ["arn:aws:iam::123456789012:user/admin"]
    prefix_access = {
      "project=guitar/" = { write = ["arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-apply"] }
    }
  }

  assert {
    condition     = !contains([for s in jsondecode(output.policy).Statement : s.Sid], "DenyStateWritesByReaders")
    error_message = "DenyStateWritesByReaders must be omitted when no principal is read-only"
  }
}

run "rejects_prefix_access_without_admins" {
  command = plan

  variables {
    prefix_access = {
      "project=guitar/" = { read = ["arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-plan"] }
    }
  }

  expect_failures = [var.prefix_access]
}

run "rejects_overlapping_prefixes" {
  command = plan

  variables {
    admin_principal_arns = ["arn:aws:iam::123456789012:user/admin"]
    prefix_access = {
      "project=guitar/"          = { read = ["arn:aws:iam::123456789012:role/a"] }
      "project=guitar/env=prod/" = { read = ["arn:aws:iam::123456789012:role/b"] }
    }
  }

  expect_failures = [var.prefix_access]
}

run "rejects_wildcard_prefix" {
  command = plan

  variables {
    admin_principal_arns = ["arn:aws:iam::123456789012:user/admin"]
    prefix_access = {
      "project=*/" = { read = ["arn:aws:iam::123456789012:role/a"] }
    }
  }

  expect_failures = [var.prefix_access]
}

run "rejects_wildcard_principal" {
  command = plan

  variables {
    admin_principal_arns = ["arn:aws:iam::123456789012:role/acme-technologies-*"]
  }

  expect_failures = [var.admin_principal_arns]
}

run "rejects_entry_without_principals" {
  command = plan

  variables {
    admin_principal_arns = ["arn:aws:iam::123456789012:user/admin"]
    prefix_access = {
      "project=guitar/" = {}
    }
  }

  expect_failures = [var.prefix_access]
}

# --- Owners-only mode and the person check ------------------------------------

run "owners_only_policy" {
  command = plan

  variables {
    owners_only = true
    admin_principal_arns = [
      "arn:aws:iam::123456789012:root",
      "arn:aws:iam::123456789012:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AdministratorAccess_0123456789abcdef",
    ]
  }

  assert {
    condition     = [for s in jsondecode(output.policy).Statement : s.Sid] == ["DenyInsecureTransport", "DenyAllButTheAdmins"]
    error_message = "the owners-only policy must hold exactly DenyInsecureTransport and DenyAllButTheAdmins"
  }

  assert {
    condition = (
      jsondecode(output.policy).Statement[1].Effect == "Deny" &&
      jsondecode(output.policy).Statement[1].Principal == "*" &&
      jsondecode(output.policy).Statement[1].Action == "s3:*" &&
      jsondecode(output.policy).Statement[1].Resource == [
        "arn:aws:s3:::acme-technologies-tfstate",
        "arn:aws:s3:::acme-technologies-tfstate/*",
      ] &&
      jsonencode(jsondecode(output.policy).Statement[1].Condition.ArnNotEquals["aws:PrincipalArn"]) == jsonencode(var.admin_principal_arns)
    )
    error_message = "DenyAllButTheAdmins must deny s3:* on the bucket and its objects to everyone but the admins"
  }
}

run "person_check_in_owners_only_mode" {
  command = plan

  variables {
    owners_only = true
    admin_principal_arns = [
      "arn:aws:iam::123456789012:root",
      "arn:aws:iam::123456789012:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AdministratorAccess_0123456789abcdef",
    ]
    admin_sessions = {
      "arn:aws:iam::123456789012:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AdministratorAccess_0123456789abcdef" = ["owner-one", "owner-two"]
    }
  }

  assert {
    condition     = [for s in jsondecode(output.policy).Statement : s.Sid] == ["DenyInsecureTransport", "DenyAllButTheAdmins", "DenyOtherSessionsOf0"]
    error_message = "the person check must add DenyOtherSessionsOf0 after DenyAllButTheAdmins"
  }

  assert {
    condition = (
      jsondecode(output.policy).Statement[2].Effect == "Deny" &&
      jsondecode(output.policy).Statement[2].Principal == "*" &&
      jsondecode(output.policy).Statement[2].Action == "s3:*" &&
      jsondecode(output.policy).Statement[2].Resource == [
        "arn:aws:s3:::acme-technologies-tfstate",
        "arn:aws:s3:::acme-technologies-tfstate/*",
      ] &&
      jsonencode(jsondecode(output.policy).Statement[2].Condition) == jsonencode({
        ArnEquals     = { "aws:PrincipalArn" = "arn:aws:iam::123456789012:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AdministratorAccess_0123456789abcdef" }
        StringNotLike = { "aws:userid" = ["*:owner-one", "*:owner-two"] }
      })
    )
    error_message = "DenyOtherSessionsOf0 must deny s3:* to sessions of the role whose aws:userid is not one of the named people"
  }
}

run "person_check_in_hardened_mode" {
  command = plan

  variables {
    admin_principal_arns = [
      "arn:aws:iam::123456789012:user/admin",
      "arn:aws:iam::123456789012:role/acme-technologies-infra-ci-apply",
    ]
    prefix_access = {
      "project=infra/env=prod/infra-prod.tfstate" = {
        read  = ["arn:aws:iam::123456789012:role/acme-technologies-infra-ci-plan"]
        write = ["arn:aws:iam::123456789012:role/acme-technologies-infra-ci-apply"]
      }
      "project=guitar/" = {
        read  = ["arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-plan"]
        write = ["arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-apply"]
      }
    }
    admin_sessions = {
      "arn:aws:iam::123456789012:role/acme-technologies-infra-ci-apply" = ["ci-session"]
    }
  }

  assert {
    condition     = contains([for s in jsondecode(output.policy).Statement : s.Sid], "DenyOtherSessionsOf0")
    error_message = "the person check must add DenyOtherSessionsOf0 in the hardened mode"
  }

  assert {
    condition = (
      jsonencode([for s in jsondecode(output.policy).Statement : s if s.Sid != "DenyOtherSessionsOf0"]) ==
      jsonencode(jsondecode(run.hardened_policy.policy).Statement)
    )
    error_message = "every other statement must equal the hardened policy's"
  }
}

run "empty_admin_sessions_changes_nothing" {
  command = plan

  variables {
    admin_principal_arns = [
      "arn:aws:iam::123456789012:user/admin",
      "arn:aws:iam::123456789012:role/acme-technologies-infra-ci-apply",
    ]
    prefix_access = {
      "project=infra/env=prod/infra-prod.tfstate" = {
        read  = ["arn:aws:iam::123456789012:role/acme-technologies-infra-ci-plan"]
        write = ["arn:aws:iam::123456789012:role/acme-technologies-infra-ci-apply"]
      }
      "project=guitar/" = {
        read  = ["arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-plan"]
        write = ["arn:aws:iam::123456789012:role/acme-technologies-guitar-ci-apply"]
      }
    }
    admin_sessions = {}
  }

  assert {
    condition     = output.policy == run.hardened_policy.policy
    error_message = "an empty admin_sessions must leave the policy byte-for-byte unchanged"
  }
}

run "rejects_owners_only_with_prefix_access" {
  command = plan

  variables {
    owners_only          = true
    admin_principal_arns = ["arn:aws:iam::123456789012:user/admin"]
    prefix_access = {
      "project=guitar/" = { read = ["arn:aws:iam::123456789012:role/a"] }
    }
  }

  expect_failures = [var.owners_only]
}

run "rejects_owners_only_without_admins" {
  command = plan

  variables {
    owners_only = true
  }

  expect_failures = [var.owners_only]
}

run "rejects_session_for_a_non_admin" {
  command = plan

  variables {
    owners_only          = true
    admin_principal_arns = ["arn:aws:iam::123456789012:user/admin"]
    admin_sessions = {
      "arn:aws:iam::123456789012:role/other" = ["owner-one"]
    }
  }

  expect_failures = [var.admin_sessions]
}

run "rejects_wildcard_session" {
  command = plan

  variables {
    owners_only          = true
    admin_principal_arns = ["arn:aws:iam::123456789012:role/sso"]
    admin_sessions = {
      "arn:aws:iam::123456789012:role/sso" = ["owner-*"]
    }
  }

  expect_failures = [var.admin_sessions]
}

run "rejects_empty_session_list" {
  command = plan

  variables {
    owners_only          = true
    admin_principal_arns = ["arn:aws:iam::123456789012:role/sso"]
    admin_sessions = {
      "arn:aws:iam::123456789012:role/sso" = []
    }
  }

  expect_failures = [var.admin_sessions]
}

run "rejects_sessions_in_tls_only_mode" {
  command = plan

  variables {
    admin_principal_arns = ["arn:aws:iam::123456789012:role/sso"]
    admin_sessions = {
      "arn:aws:iam::123456789012:role/sso" = ["owner-one"]
    }
  }

  expect_failures = [var.admin_sessions]
}

run "rejects_session_for_a_user" {
  command = plan

  variables {
    owners_only          = true
    admin_principal_arns = ["arn:aws:iam::123456789012:user/admin"]
    admin_sessions = {
      "arn:aws:iam::123456789012:user/admin" = ["owner-one"]
    }
  }

  expect_failures = [var.admin_sessions]
}

run "rejects_session_for_root" {
  command = plan

  variables {
    owners_only          = true
    admin_principal_arns = ["arn:aws:iam::123456789012:root"]
    admin_sessions = {
      "arn:aws:iam::123456789012:root" = ["owner-one"]
    }
  }

  expect_failures = [var.admin_sessions]
}
