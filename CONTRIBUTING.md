# Contributing to This Repository

Thank you for your interest in contributing to this repository. Please note that
this repository contains generated code. As such, we do not accept direct
changes or pull requests. Instead, we encourage you to follow the guidelines
below to report issues and suggest improvements.

## How to Report Issues

We use GitHub issues to track bugs and enhancements. Found a bug in the source
code? Want to propose a new feature or enhancement?

Before you submit your issue, search the [issues repository](https://github.com/gravitee-io/issues/issues);
maybe your question has already been answered.

[Report a new issue](https://github.com/gravitee-io/issues/issues/new/choose)

> Issues are only for bug reports, enhancement requests, and new feature
> requests. For general questions and discussions, use the
> [Community forum](https://community.gravitee.io?utm_source=contributing).

Providing the following information will help us deal with your issue quickly:

* **Tag the issue with `project: AM`**
* **Overview of the issue**: describe the issue and why this is a bug for you.
* **Gravitee AM version(s)**: possible regression? (See [COMPATIBILITY.md](COMPATIBILITY.md) for the supported provider-to-AM mapping.)
* **Terraform CLI version**: e.g. `1.9.*`
* **Terraform Provider version**: e.g. `0.0.1`
* **Do you have logs, traces, server error stack traces?** Add these to the issue's description.

## Releasing (maintainers)

Merging a release commit to `main` publishes the provider. The
[Release workflow](.github/workflows/release.yaml) runs on every push to `main`
that changes `.speakeasy/gen.lock` or `.speakeasy/gen.yaml`, and releases only
when the head commit subject is `release: X.Y.Z` (or `release: X.Y.Z (#N)`, as
a squash merge writes it) and `X.Y.Z` equals `management.releaseVersion` in
`.speakeasy/gen.lock`.

1. On a branch, set `terraform.version` in `.speakeasy/gen.yaml` and run
   `make speakeasy`, so `gen.lock` carries the new `releaseVersion`.
2. Make it a single commit with the subject `release: X.Y.Z`, for example
   `release: 0.2.0` with `releaseVersion: 0.2.0` in `gen.lock`.
3. Open the pull request with the same title and merge it, squash or rebase,
   without editing the commit subject.

The workflow then tags `vX.Y.Z`, publishes the release with GoReleaser and
announces it on Slack, in the channel of the APIM Terraform provider's releases. Any
other push skips the release: a subject such as `chore: x`, or a version that
does not match `gen.lock` (a warning says so). The workflow refuses a version
whose tag already exists.

To check a release without publishing, run the workflow by hand: its `dry_run`
input defaults to `true` and builds a snapshot without tagging.
