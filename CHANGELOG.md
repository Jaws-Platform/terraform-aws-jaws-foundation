# Changelog

## [0.6.0](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/compare/v0.5.0...v0.6.0) (2026-12-02)


### Features

* **private-bucket:** grant cloudfront distributions read and list access to named folders ([#28](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/issues/28)) ([3dafa68](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/commit/3dafa68ed71430368940acd0fb247e5cabcf5ac8))

## [0.5.0](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/compare/v0.4.0...v0.5.0) (2026-12-02)


### Features

* **alternate-contacts:** add a module for aws account alternate contacts ([#26](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/issues/26)) ([3f21a3e](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/commit/3f21a3e9d5a762285f609252849c844356f8b3d2))

## [0.4.0](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/compare/v0.3.0...v0.4.0) (2026-11-30)


### Features

* **private-bucket:** keep every version when the noncurrent expiry is null ([#21](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/issues/21)) ([0ef4aaf](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/commit/0ef4aaf3d09cb93c0416e4e0f035dcf11dfaa8e8))

## [0.3.0](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/compare/v0.2.0...v0.3.0) (2026-11-30)


### ⚠ BREAKING CHANGES

* **identity-center-access:** take several users and permission sets per call ([#19](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/issues/19))

### Features

* **identity-center-access:** take several users and permission sets per call ([#19](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/issues/19)) ([3216c16](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/commit/3216c16400a828fb5977b626b89c8f4e0dc65227))

## [0.2.0](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/compare/v0.1.3...v0.2.0) (2026-11-22)


### Features

* **context:** accept a GitHub owner as organization and any casing of managed_by ([#16](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/issues/16)) ([3978f40](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/commit/3978f40a412e0cce550b3e87857eab5665d452c5))
* **private-bucket:** add an opt-in hardened policy naming who may reach the bucket ([#15](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/issues/15)) ([9d90957](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/commit/9d909571f9356d5a75a57e557f29eb20dafa8afd))

## [0.1.3](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/compare/v0.1.2...v0.1.3) (2026-11-22)


### Bug Fixes

* **tfstate-bucket:** deny replication writes into the state bucket ([#13](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/issues/13)) ([c0780d0](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/commit/c0780d0a6597c4421a05ea0199d6d5603423e1c5))

## [0.1.2](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/compare/v0.1.1...v0.1.2) (2026-11-20)


### Bug Fixes

* name the organization Jaws-Platform in addresses and links ([#10](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/issues/10)) ([57dd408](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/commit/57dd40849d97a5d5b00c584b85f4b823d4e616cd))

## [0.1.1](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/compare/v0.1.0...v0.1.1) (2026-11-20)


### Bug Fixes

* move the registry address and links to the Jaws-Platform organization ([#6](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/issues/6)) ([7018a32](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/commit/7018a32f888f50d5ba563c9f8ffe9fd5b2ded4a9))
* use the lowercase jaws-platform namespace in addresses and links ([#7](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/issues/7)) ([85415da](https://github.com/Jaws-Platform/terraform-aws-jaws-foundation/commit/85415daca418a2bf4c912454a1e9b07ad34ef498))

## 0.1.0 (2026-11-20)


### Features

* add the foundation modules and the account bootstrap root module ([#4](https://github.com/jwallace145/terraform-aws-jaws-foundation/issues/4)) ([8756826](https://github.com/jwallace145/terraform-aws-jaws-foundation/commit/87568261b3bf69e8c729dcc4674f111f6986dc98))
