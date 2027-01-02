# Changelog

## [0.11.0](https://github.com/jpe-opentofu/tf-aws-infra/compare/v0.10.1...v0.11.0) (2027-01-02)


### Features

* **audit-archives:** keep audit log files without expiry ([#26](https://github.com/jpe-opentofu/tf-aws-infra/issues/26)) ([53a5792](https://github.com/jpe-opentofu/tf-aws-infra/commit/53a5792522ee94cff3f2cf55aa5d7db9b7782ce8))

## [0.10.1](https://github.com/jpe-opentofu/tf-aws-infra/compare/v0.10.0...v0.10.1) (2027-01-02)


### Bug Fixes

* **github-events:** take AWS credentials from the secrets engine ([#24](https://github.com/jpe-opentofu/tf-aws-infra/issues/24)) ([3414765](https://github.com/jpe-opentofu/tf-aws-infra/commit/34147651a8aeb6c84c400b4d2759a05f03bc9b25))

## [0.10.0](https://github.com/jpe-opentofu/tf-aws-infra/compare/v0.9.0...v0.10.0) (2026-12-31)


### Features

* **audit-archives:** keep the audit archives for three years ([#19](https://github.com/jpe-opentofu/tf-aws-infra/issues/19)) ([959a7fb](https://github.com/jpe-opentofu/tf-aws-infra/commit/959a7fbcafc0c5b7e94b54a8689ecf17ed3b8ae4))

## [0.9.0](https://github.com/jpe-opentofu/tf-aws-infra/compare/v0.8.0...v0.9.0) (2026-12-30)


### Features

* **aws-audit-log:** add the locked archive of the account's audit log ([#17](https://github.com/jpe-opentofu/tf-aws-infra/issues/17)) ([9f3eaa6](https://github.com/jpe-opentofu/tf-aws-infra/commit/9f3eaa6783e0565a93b6e960d7c8f3fe60c04846))

## [0.8.0](https://github.com/jpe-opentofu/tf-aws-infra/compare/v0.7.0...v0.8.0) (2026-12-30)


### Features

* **archive:** add encrypted long-term archive buckets, off by default ([#9](https://github.com/jpe-opentofu/tf-aws-infra/issues/9)) ([ce809fa](https://github.com/jpe-opentofu/tf-aws-infra/commit/ce809fa272a58ff83bfee9bcdf7e2f64509a30a7))

## [0.7.0](https://github.com/jpe-opentofu/tf-aws-infra/compare/v0.6.0...v0.7.0) (2026-12-30)


### Features

* **github-audit-log:** tag every part of the archive ([#14](https://github.com/jpe-opentofu/tf-aws-infra/issues/14)) ([32d6c19](https://github.com/jpe-opentofu/tf-aws-infra/commit/32d6c19f8b7110538de86eaebc232db0a99f04d0))

## [0.6.0](https://github.com/jpe-opentofu/tf-aws-infra/compare/v0.5.0...v0.6.0) (2026-12-30)


### Features

* **github-audit-log:** use the login provider that the account owner adds ([#12](https://github.com/jpe-opentofu/tf-aws-infra/issues/12)) ([26e4bac](https://github.com/jpe-opentofu/tf-aws-infra/commit/26e4bacbd930b5e36fe28a85b06e789e5e85a048))

## [0.5.0](https://github.com/jpe-opentofu/tf-aws-infra/compare/v0.4.0...v0.5.0) (2026-12-30)


### Features

* **github-audit-log:** add a locked archive for the enterprise audit log ([#10](https://github.com/jpe-opentofu/tf-aws-infra/issues/10)) ([3543089](https://github.com/jpe-opentofu/tf-aws-infra/commit/35430890a31319891d1cb68ad492b9a5d966b92c))

## [0.4.0](https://github.com/jpe-opentofu/tf-aws-infra/compare/v0.3.0...v0.4.0) (2026-12-27)


### Features

* **github-events:** publish the queue's address ([#7](https://github.com/jpe-opentofu/tf-aws-infra/issues/7)) ([9d53658](https://github.com/jpe-opentofu/tf-aws-infra/commit/9d536581e7aa81061fb27eef2ee3501f91ecda0e))

## [0.3.0](https://github.com/jpe-opentofu/tf-aws-infra/compare/v0.2.0...v0.3.0) (2026-12-27)


### Features

* **github-events:** queue organization webhook events ([#5](https://github.com/jpe-opentofu/tf-aws-infra/issues/5)) ([fac2dfe](https://github.com/jpe-opentofu/tf-aws-infra/commit/fac2dfe9c9f3f60d7afb29376ee59d6cf3ed6fa9))

## [0.2.0](https://github.com/jpe-opentofu/tf-aws-infra/compare/v0.1.0...v0.2.0) (2026-12-23)


### Features

* **archive:** declare the two access roles of the cold archive ([#3](https://github.com/jpe-opentofu/tf-aws-infra/issues/3)) ([3b85d7d](https://github.com/jpe-opentofu/tf-aws-infra/commit/3b85d7d2ee00b2551244b8332717fb11d922ed29))

## 0.1.0 (2026-12-20)


### Features

* **ci:** enable tagged AWS root releases ([#1](https://github.com/jpe-opentofu/tf-aws-infra/issues/1)) ([be8ed16](https://github.com/jpe-opentofu/tf-aws-infra/commit/be8ed1686acae276fa7d9f8edc139f47ac18801d))
* import the aws-infra stack ([6fa36a0](https://github.com/jpe-opentofu/tf-aws-infra/commit/6fa36a000de31f76bc61c1fc6d4bf691030ea5f9))
