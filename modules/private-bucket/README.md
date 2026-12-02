# private-bucket

Part of [`Jaws-Platform/jaws-foundation/aws`](https://registry.terraform.io/modules/Jaws-Platform/jaws-foundation/aws/latest) · [Registry](https://registry.terraform.io/modules/Jaws-Platform/jaws-foundation/aws/latest/submodules/private-bucket) · [Source](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/tree/main/modules/private-bucket)

A private S3 bucket for durable project data that must outlive the stack
that produces it, such as the game records a bot writes. Versioned,
SSE-S3 encrypted with a bucket key, Block Public Access on,
`BucketOwnerEnforced`, and a TLS-only bucket policy, a hardened one, or one that also lets named CloudFront distributions read named folders. Noncurrent object
versions expire after `noncurrent_version_expiration_days` (30 by default),
or never when it is `null`, and incomplete multipart uploads are aborted
after 7 days.

**An archive.** Set `noncurrent_version_expiration_days` to `null` to keep
every version of every object, for a bucket whose history is the point, such
as a mirror of a repository. Every overwrite and delete then stays stored,
and billed, until an administrator removes it.

**Short-lived data.** Set `current_object_expiration_days` to expire current
objects too, for data that is copied elsewhere at once, such as the outputs of
ephemeral tasks. On a versioned bucket, expiring a current object only hides
it behind a delete marker: its data is removed when the old version expires
after `noncurrent_version_expiration_days`. With that set to `null`, nothing
is ever removed, so don't combine the two for short-lived data.

`prevent_destroy` is hard-coded: a `terraform destroy` of the stack keeps
the bucket and its objects, by design. Who may read and write the objects is
decided by the callers' IAM policies; the bucket policy grants nothing, unless
`cloudfront_readers` is set ([CloudFront readers](#cloudfront-readers)). Set
`access` to bound them as well ([Hardened bucket policy](#hardened-bucket-policy)).

The bucket carries `Name` and `Component` tags; every other tag comes
from the caller's provider `default_tags`.

## Usage

```hcl
module "records" {
  source  = "Jaws-Platform/jaws-foundation/aws//modules/private-bucket"
  version = "0.5.0" # x-release-please-version

  name = "acme-chess-bot-records"
}
```

## Hardened bucket policy

Without `access` (and `cloudfront_readers`) the policy only requires TLS, and anyone in the account whose
IAM allows S3 can read, overwrite or delete the objects. With it, the policy
also names who may reach the bucket at all:

```hcl
module "records" {
  source  = "Jaws-Platform/jaws-foundation/aws//modules/private-bucket"
  version = "0.5.0" # x-release-please-version

  name = "acme-chess-bot-records"

  access = {
    # Anything, the bucket's configuration and policy included: the owner's
    # break-glass principals and the role that applies this bucket.
    admin_principal_arns = [
      "arn:aws:iam::123456789012:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AdministratorAccess_0123456789abcdef",
      "arn:aws:iam::123456789012:root",
      "arn:aws:iam::123456789012:role/acme-chess-bot-ci-apply",
    ]
    writers = { "records/" = [module.bot.role_arn] } # adds under records/; never reads or deletes
    readers = {}                                     # only the admins read
    # Lists without reading: the plan role, whose refresh calls HeadBucket,
    # which S3 authorizes as s3:ListBucket.
    listers = ["arn:aws:iam::123456789012:role/acme-chess-bot-ci-plan"]
  }
}
```

Every statement is a `Deny` for `Principal = "*"` matched on `aws:PrincipalArn`
(exact ARNs: a wildcard is refused), so it grants nothing; a principal still
needs an IAM policy that allows the action:

| Statement | Denies |
|---|---|
| `DenyInsecureTransport` | Any request without TLS |
| `DenyUnlistedListing` | `s3:ListBucket*`, and so `HeadBucket`, to anyone not in `access` (the role that plans the bucket goes in `listers`) |
| `DenyReadsOutsidePrefixes` | Object reads outside every `readers` prefix (every object, with no readers) to anyone but the admins |
| `DenyReadsUnderPrefix<N>` | Object reads under `readers` prefix `N` to anyone but its readers and the admins |
| `DenyWritesOutsidePrefixes` | Adding or overwriting objects outside every `writers` prefix to anyone but the admins |
| `DenyWritesUnderPrefix<N>` | Adding or overwriting objects under `writers` prefix `N` to anyone but its writers and the admins |
| `DenyDeletesAndReplication` | Deleting, restoring or replicating any object to anyone but the admins |
| `DenyUnmanagedConfiguration` | Bucket configuration changes, the bucket policy included, to anyone but the admins |

A writer adds and overwrites objects (`s3:PutObject*`,
`s3:AbortMultipartUpload`); overwritten versions stay recoverable until
`noncurrent_version_expiration_days`. Only the admins delete, restore or
replicate objects (`s3:DeleteObject*`, `s3:RestoreObject`, and S3
replication's own write actions, `s3:ReplicateObject`, `s3:ReplicateDelete`,
`s3:ReplicateTags` and `s3:ObjectOwnerOverrideToBucketOwner`, which
`s3:PutObject*` does not match). List the role that applies this bucket in
`admin_principal_arns`, or its next apply cannot update the policy. The account
root user is denied too, unless listed, but can always delete a bucket policy
as a last resort.

## CloudFront readers

`cloudfront_readers` lets a CloudFront distribution that uses an origin access
control read named folders, such as a private site served from a mirror:

```hcl
module "mirror" {
  source  = "Jaws-Platform/jaws-foundation/aws//modules/private-bucket"
  version = "0.5.0" # x-release-please-version

  name = "acme-docs-mirror"

  cloudfront_readers = [{
    distribution_arn = "arn:aws:cloudfront::123456789012:distribution/E1234567890ABC"
    prefixes         = ["documents/formation/", "documents/compliance/"]
  }]
}
```

Each entry adds two `Allow` statements for the `cloudfront.amazonaws.com`
service principal, conditioned on the distribution's exact ARN (`AWS:SourceArn`):

| Statement | Allows |
|---|---|
| `AllowCloudFrontRead<N>` | `s3:GetObject` on the objects under entry `N`'s prefixes |
| `AllowCloudFrontList<N>` | `s3:ListBucket`, limited by `s3:prefix` to entry `N`'s prefixes, so the bucket root and other folders can't be listed |

The policy stays non-public under Block Public Access: the principal is a fixed
service principal and `aws:SourceArn` is fixed, which S3 doesn't count as
public ([The meaning of "public"](https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-control-block-public-access.html#access-control-block-public-access-policy-status)).
`DenyInsecureTransport` applies to CloudFront requests too. Prefixes take
letters, digits and `! _ . ' ( ) = -`, with `/` between segments and at the
end; wildcards, `.` and `..` segments, and the whole bucket are refused.
`cloudfront_readers` can't be combined with `access` yet.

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
| [aws_s3_bucket.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_lifecycle_configuration.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_ownership_controls.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_policy.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_public_access_block.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_versioning.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| name | Name of the bucket, for example `acme-chess-bot-records`. Also the value of its `Name` tag. | `string` | n/a | yes |
| access | Who may reach the bucket's objects and change its configuration. `null` keeps the<br/>policy to the TLS rule (and `cloudfront_readers`' allows, when set). With it, every statement is a deny matched on<br/>`aws:PrincipalArn` (exact ARNs, no wildcards), so it bounds what IAM allows and<br/>grants nothing:<br/><br/>- `admin_principal_arns`: may do anything, the bucket's configuration and policy<br/>  included. List the owner's break-glass principals and the role that applies<br/>  this bucket, or its next apply cannot update the policy.<br/>- `writers`: prefix => principals that may add or overwrite objects under that<br/>  prefix (`""` is the whole bucket). Writers do not read, and only the admins<br/>  delete, restore or replicate objects.<br/>- `readers`: prefix => principals that may read objects under that prefix.<br/>- `listers`: principals that may list the bucket, and so check it exists<br/>  (`HeadBucket` is authorized as `s3:ListBucket`), without reading or writing<br/>  objects: the role that plans this bucket, whose refresh calls `HeadBucket`.<br/><br/>Anyone in `access` may list the bucket; nobody else may. A prefix is `""` or ends in<br/>`/`, and no two prefixes of one map overlap. | <pre>object({<br/>    admin_principal_arns = list(string)<br/>    writers              = optional(map(list(string)), {})<br/>    readers              = optional(map(list(string)), {})<br/>    listers              = optional(list(string), [])<br/>  })</pre> | `null` | no |
| cloudfront\_readers | CloudFront distributions that may read named folders of the bucket. Each entry<br/>gives one distribution (`distribution_arn`, exact, no wildcards) `s3:GetObject`<br/>on the objects under its `prefixes`, and `s3:ListBucket` limited by `s3:prefix`<br/>to the same folders, so it can neither read another folder nor list the bucket<br/>root. A prefix is made of letters, digits and `! _ . ' ( ) = -`, with `/` between<br/>segments and at the end, such as `documents/formation/`; wildcards (`*`, `?`),<br/>`.` and `..` segments, `""` and `/` (the whole bucket) are not allowed, and no two<br/>prefixes of one entry overlap.<br/><br/>The distribution must reach the bucket through an origin access control: the<br/>statements are allows for the `cloudfront.amazonaws.com` service principal,<br/>conditioned on `AWS:SourceArn`, and are the only grant a service principal has.<br/>They can't be combined with `access` yet: its fences match `aws:PrincipalArn`,<br/>which a CloudFront request doesn't carry. | <pre>list(object({<br/>    distribution_arn = string<br/>    prefixes         = list(string)<br/>  }))</pre> | `[]` | no |
| component | Value of the `Component` tag on the bucket. | `string` | `"private-bucket"` | no |
| current\_object\_expiration\_days | Expire current objects this many days after they are written, for short-lived data such as task results. `null` keeps them forever. The bucket is versioned, so the data itself is removed only when the expired object's old version expires (`noncurrent_version_expiration_days`). | `number` | `null` | no |
| noncurrent\_version\_expiration\_days | Overwritten and deleted object versions are kept this many days before they expire. `null` keeps every version forever. | `number` | `30` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| arn | ARN of the bucket, for IAM policies. |
| name | Name of the bucket, for `aws s3 sync` targets and IAM policies. |
<!-- END_TF_DOCS -->
